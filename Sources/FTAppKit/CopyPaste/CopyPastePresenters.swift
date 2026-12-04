import AppKit
import FTFoundation
import FTOperations

/// The review: the sheet, or for one item that already exists (a file, a package, a type mismatch) the plain alert
/// Finder asks. Either starts the paste through one guard, so it starts once.
@MainActor
final class CopyPasteReviewPresenter: PasteReviewPresenting {
    static let shared = CopyPasteReviewPresenter()

    /// The analysis being started; a second start of it is refused.
    private var startInFlight: String?
    /// The time the rows' dates are written against.
    var now: () -> Double = { AppClock.now.epochMilliseconds }
    /// The sheet up, if any.
    private(set) weak var sheet: CopyPasteReviewSheet?
    /// The single-conflict alert up, if any.
    private(set) weak var alert: AlertCard?

    /// The review, opened on `policy` (a retry's opens on the retry policy).
    func review(
        _ report: CopyPasteAnalysisReport, action: WriteOperationAction, policy: CopyPastePolicy,
        clearsCutClipboard: String?, actions: WindowWriteActions
    ) {
        guard let tab = actions.tab, let window = tab.window, window.contentView != nil,
            let copyLike = CopyLikeAction(action)
        else { return }
        let model = ReviewSheetModel(report: report, action: copyLike, policy: policy, now: now())
        // A review that goes without starting its write leaves the tree nothing to select when the next one ends.
        let session = actions.session
        let wentWithoutStarting: () -> Void = { [weak session] in session?.pendingTreeSelectionPath = nil }
        let start: (CopyPastePolicy, [CopyPasteNodeOverride]) async -> Bool = { [weak self] in
            guard let self else { return false }
            return await self.start(
                report, policy: $0, overrides: $1, action: action, clearsCutClipboard: clearsCutClipboard,
                actions: actions)
        }
        if let node = ReviewSheetText.singleConflict(model.review, summary: model.summary) {
            presentAlert(
                node, model: model, on: tab, in: window, start: start, wentWithoutStarting: wentWithoutStarting)
        } else {
            presentSheet(model, on: tab, in: window, start: start, wentWithoutStarting: wentWithoutStarting)
        }
    }

    /// True once the operation is under way; false when it didn't start (busy, or a refusal, which is told), so the
    /// review can let the person try again.
    func start(
        _ report: CopyPasteAnalysisReport, policy: CopyPastePolicy, overrides: [CopyPasteNodeOverride],
        action: WriteOperationAction, clearsCutClipboard: String?, actions: WindowWriteActions
    ) async -> Bool {
        // A second click on the start button must not start it again.
        guard startInFlight != report.analysisId else { return false }
        startInFlight = report.analysisId
        defer { if startInFlight == report.analysisId { startInFlight = nil } }
        let outcome = await actions.startCopyPaste(
            report, policy: policy, action: action, overrides: overrides, clearsCutClipboard: clearsCutClipboard)
        if case .queued = outcome { return true }
        return false
    }

    private func presentSheet(
        _ model: ReviewSheetModel, on tab: MainWindowController, in window: NSWindow,
        start: @escaping (CopyPastePolicy, [CopyPasteNodeOverride]) async -> Bool,
        wentWithoutStarting: @escaping () -> Void
    ) {
        let sheet = CopyPasteReviewSheet(model: model)
        let scrim = CopyPasteDialogs.present(sheet, placement: .sheet, on: tab, in: window)
        self.sheet = sheet
        // A drop from another app whose review goes without starting it is forgotten with it. A start under way
        // takes it itself, and one that fails once the review has gone lets go of it.
        let analysisId = model.report.analysisId
        scrim.alsoOnDismiss { [weak sheet] in
            if sheet?.starting != true {
                TabDragDrop.externalDropAnalyses.remove(analysisId)
                wentWithoutStarting()
            }
        }
        sheet.onClose = { [weak scrim] in scrim?.dismiss() }
        sheet.onStart = { [weak sheet, weak scrim] in
            // One start only: the button is busy while starting, and works again if the start failed or threw.
            guard let sheet, !sheet.starting else { return }
            sheet.starting = true
            Task { @MainActor in
                let started = await start(model.policy, model.nodeOverrides)
                if started {
                    scrim?.dismiss()
                } else {
                    if scrim?.isDismissed ?? true { TabDragDrop.externalDropAnalyses.remove(analysisId) }
                    sheet.starting = false
                    sheet.window?.makeFirstResponder(sheet.primaryButton)
                }
            }
        }
    }

    /// One item that already exists, asked as Finder does: Cancel aside, Replace (red; not where it can't be done),
    /// Keep Both as the default. Return is Keep Both, Escape is Cancel.
    private func presentAlert(
        _ node: ReviewNode, model: ReviewSheetModel, on tab: MainWindowController, in window: NSWindow,
        start: @escaping (CopyPastePolicy, [CopyPasteNodeOverride]) async -> Bool,
        wentWithoutStarting: @escaping () -> Void
    ) {
        var scrim: DialogScrim?
        var starting = false
        let analysisId = model.report.analysisId
        var card: AlertCard? { scrim?.panel as? AlertCard }
        func close() { scrim?.dismiss() }
        func choose(_ choice: CopyPasteChoice) {
            guard !starting else { return }
            starting = true
            for button in card?.allButtons ?? [] { button.isEnabled = false }
            Task { @MainActor in
                let started = await start(model.policy, [CopyPasteNodeOverride(nodeId: node.id, action: choice)])
                if started {
                    close()
                } else {
                    // The review went while it was starting: a drop from another app is forgotten now.
                    if scrim == nil { TabDragDrop.externalDropAnalyses.remove(analysisId) }
                    starting = false
                    for button in card?.allButtons ?? [] { button.isEnabled = true }
                    if let primary = card?.defaultButton { card?.window?.makeFirstResponder(primary) }
                }
            }
        }
        var buttons: [AlertButton] = []
        if node.replaceBlockedReason == nil {
            buttons.append(
                AlertButton(title: CopyPasteReview.label(.overwrite), variant: .destructive) { choose(.overwrite) })
        }
        buttons.append(AlertButton(title: CopyPasteReview.label(.keepBoth), variant: .default) { choose(.keepBoth) })
        let content = AlertContent(
            title: model.text.title, message: ReviewSheetText.singleConflictMessage(node), buttons: buttons,
            stacked: false, aside: AlertButton(title: "Cancel") { close() }, onEscape: { close() },
            onReturn: { choose(.keepBoth) })
        let shown = InWindowAlerts.present(content, in: window)
        CopyPasteDialogs.track(shown, on: tab)
        scrim = shown
        // The buttons hold the scrim through `close`, and the scrim holds the buttons: let go once it is away.
        shown.alsoOnDismiss { scrim = nil }
        // A drop from another app whose review goes without starting it is forgotten with it; a start under way takes
        // it itself.
        shown.alsoOnDismiss {
            if !starting {
                TabDragDrop.externalDropAnalyses.remove(analysisId)
                wentWithoutStarting()
            }
        }
        alert = shown.panel as? AlertCard
    }
}

/// What a finished operation with something to read shows: the result sheet for the copy-like actions, batch rename,
/// Undo and Redo; an alert with the message and its detail lines for the others.
@MainActor
final class CopyPasteResultPresenter: WriteResultPresenting {
    static let shared = CopyPasteResultPresenter()

    /// The sheet up, if any.
    private(set) weak var sheet: CopyPasteResultSheet?

    func present(_ event: WriteOperationEvent, in tab: MainWindowController) {
        guard let result = event.result else { return }
        guard WriteResultNoticeText.hasResultSheet(event.action) else {
            let summary = result.summary
            let input = WriteResultNoticeInput(
                error: result.error, totalItemCount: summary.totalItemCount,
                completedItemCount: summary.completedItemCount, failedItemCount: summary.failedItemCount,
                skippedItemCount: summary.skippedItemCount, cancelledItemCount: summary.cancelledItemCount,
                itemErrors: result.items.map(\.error))
            tab.showNotice(
                title: ProgressCardText.title(event.action, result: true),
                message: WriteResultNoticeText.message(input),
                detailLines: WriteResultNoticeText.detailLines(input))
            return
        }
        guard let window = tab.window, window.contentView != nil else { return }
        // An Undo is chosen again from the menu, with what it finds then.
        let canRetry = event.action != .undo && event.action != .redo
        // A paste of cut items, or one that moved some and copied others.
        let moves = result.mode == .cut || result.items.contains { $0.mode == .cut }
        let text = CopyPasteResultText(
            action: event.action, targetPath: result.targetPath, error: result.error,
            items: result.items.map(ResultItem.init), canRetry: canRetry, moves: moves)
        let sheet = CopyPasteResultSheet(text: text)
        let scrim = CopyPasteDialogs.present(sheet, placement: .sheet, on: tab, in: window)
        self.sheet = sheet
        // The sheet holds the folder's changes from outside, but not the operation's own read of the folder,
        // which the write's end asks for right after this: it goes through under the sheet, so
        // what the operation made shows, selected, behind it.
        Task { @MainActor [weak tab, weak scrim] in
            guard let tab, let scrim, !scrim.isDismissed, tab.folderChangesHeld(by: .dialog) else { return }
            tab.readFolderChanges(despite: .dialog)
        }
        sheet.onDone = { [weak scrim] in scrim?.dismiss() }
        sheet.onRetry = { [weak self, weak scrim, weak tab] in
            scrim?.dismiss()
            guard let self, let tab else { return }
            self.retry(event, in: tab)
        }
    }

    /// The failed and never-started top-level items, analyzed again into the same folder
    /// with the retry policy (files that arrived are skipped, half-copied folders are merged), which the review opens
    /// with and a retry with nothing to review runs with. Each item is copied or moved again as it was the first
    /// time, and what a retry moves leaves the clipboard it was on. A rename is tried again from its sheet.
    func retry(_ event: WriteOperationEvent, in tab: MainWindowController) {
        guard let result = event.result else { return }
        if event.action == .batchRename {
            tab.reopenBatchRename(after: event)
            return
        }
        guard let actions = tab.writeActions, CopyLikeAction(event.action) != nil else { return }
        let paths = CopyPasteResultText.retrySourcePaths(result.items.map(ResultItem.init))
        guard !paths.isEmpty else { return }
        // The items of a write that copied some and moved others go again as each went: a paste of both, or a move
        // that copied a sidecar a picture left behind shares.
        let moved = Set(result.items.filter { $0.mode == .cut }.compactMap(\.sourcePath).map(PathBox.init))
        let byItem = result.items.contains { $0.mode != nil }
        let movesAll = event.action == .moveTo && !byItem
        let cutSources = movesAll ? nil : paths.filter { moved.contains(PathBox($0)) }
        let moves = movesAll || !(cutSources ?? []).isEmpty
        // Only the clipboard holding these same items lets go of what the retry moves, never an unrelated one.
        var retriedCut: String?
        if moves, let contents = actions.session.clipboard?.contents, let capturedAt = contents.capturedAt,
            contents.holdsAny(of: paths)
        {
            retriedCut = capturedAt
        }
        let destination = result.targetPath ?? tab.shownFolderPath
        let action = event.action
        Task { @MainActor in
            let outcome = await actions.copyLike(
                mode: movesAll ? .cut : .copy, sources: paths, destination: destination, action: action,
                cutSources: cutSources, clearsCutClipboard: retriedCut, defaultPolicy: CopyPasteReview.retryPolicy,
                // The items that didn't go, sidecars among them, and no others.
                carriesSidecars: false)
            if case .review(let report) = outcome {
                PasteReview.presenter.review(
                    report, action: action, policy: CopyPasteReview.retryPolicy, clearsCutClipboard: retriedCut,
                    actions: actions)
            }
        }
    }
}

extension AlertCard {
    /// The answers and the aside button (Cancel), which a start disables together (`disabled={starting}`).
    fileprivate var allButtons: [SystemButton] { [asideButton].compactMap { $0 } + buttons }
}
