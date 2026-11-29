import AppKit
import WebKit

/// What the find bar over a file finds in, where the system's find bar over the text doesn't: a PDF's pages, the page
/// Quick Look shows a document in, the text it shows one in, or Markdown's Preview. Each looks without regard to case or
/// accents, marks every match, and shows the first as it is found.
@MainActor
protocol ViewerFinding: AnyObject {
    var matchCount: Int { get }
    /// The match shown, from 0.
    var matchIndex: Int? { get }
    /// Still looking: no count to give yet.
    var isFinding: Bool { get }
    /// The matches or the one shown changed.
    var onFindChange: () -> Void { get set }
    /// Looks for `text`; empty stops.
    func find(_ text: String)
    /// The next match, or the one before; it goes round at the ends. Beeps with none.
    func stepMatch(forward: Bool)
    /// The marks go.
    func stopFinding()
}

extension ViewerPDFView: ViewerFinding {
    var matchCount: Int { matches.count }
}

/// The marks' colors: every match in the system's find color, lightly, and the one shown in it fully.
enum FindColors {
    static var all: NSColor { NSColor.findHighlightColor.withAlphaComponent(0.4) }
    static var shown: NSColor { NSColor.findHighlightColor }

    /// As CSS, for a page.
    static var css: [String] {
        let color = NSColor.findHighlightColor.usingColorSpace(.sRGB) ?? .systemYellow
        func css(_ alpha: CGFloat) -> String {
            "rgba(\(Int(color.redComponent * 255)), \(Int(color.greenComponent * 255)), "
                + "\(Int(color.blueComponent * 255)), \(alpha))"
        }
        return [css(0.4), css(1)]
    }
}

/// Finds in a text view the viewer shows but doesn't edit: Markdown's Preview, or the text Quick Look shows an
/// OpenDocument text, an RTF or an RTFD file in. The marks are drawn over the text, never put in it.
@MainActor
final class TextViewFind: ViewerFinding {
    private let textView: () -> NSTextView?
    private var ranges: [NSRange] = []
    private(set) var matchIndex: Int?
    var matchCount: Int { ranges.count }
    let isFinding = false
    var onFindChange: () -> Void = {}
    /// The view the marks are in, to take them out of even once another is shown.
    private weak var marked: NSTextView?

    init(textView: @escaping () -> NSTextView?) {
        self.textView = textView
    }

    func find(_ text: String) {
        stopFinding()
        guard !text.isEmpty, let view = textView() else {
            onFindChange()
            return
        }
        let string = view.string as NSString
        var rest = NSRange(location: 0, length: string.length)
        while rest.length > 0 {
            let found = string.range(of: text, options: [.caseInsensitive, .diacriticInsensitive], range: rest)
            guard found.location != NSNotFound, found.length > 0 else { break }
            ranges.append(found)
            rest = NSRange(location: NSMaxRange(found), length: string.length - NSMaxRange(found))
        }
        marked = view
        matchIndex = ranges.isEmpty ? nil : 0
        mark()
        onFindChange()
    }

    func stepMatch(forward: Bool) {
        guard !ranges.isEmpty else {
            NSSound.beep()
            return
        }
        matchIndex = matchIndex.map { ($0 + (forward ? 1 : -1) + ranges.count) % ranges.count } ?? 0
        mark()
        onFindChange()
    }

    func stopFinding() {
        if let marked { paint(marked, ranges, nil) }
        marked = nil
        ranges = []
        matchIndex = nil
    }

    private func mark() {
        guard let view = marked else { return }
        let shown = matchIndex.map { ranges[$0] }
        paint(view, ranges, FindColors.all)
        if let shown {
            paint(view, [shown], FindColors.shown)
            view.scrollRangeToVisible(shown)
            view.showFindIndicator(for: shown)
        }
    }

    /// Draws `color` behind `ranges`, or takes it away (nil). A view of the newer text system is never asked for its
    /// layout manager, which would turn it into one of the older.
    private func paint(_ view: NSTextView, _ ranges: [NSRange], _ color: NSColor?) {
        if let layout = view.textLayoutManager, let content = layout.textContentManager {
            for range in ranges {
                guard let start = content.location(content.documentRange.location, offsetBy: range.location),
                    let end = content.location(start, offsetBy: range.length),
                    let textRange = NSTextRange(location: start, end: end)
                else { continue }
                if let color {
                    layout.setRenderingAttributes([.backgroundColor: color], for: textRange)
                } else {
                    layout.removeRenderingAttribute(.backgroundColor, for: textRange)
                }
            }
        } else if let layout = view.layoutManager {
            for range in ranges {
                if let color {
                    layout.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: range)
                } else {
                    layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: range)
                }
            }
        }
    }
}

/// Finds in the page Quick Look shows a Word document, a spreadsheet or a web archive in, by the app's script in the
/// page (`QuickLookPageScript`), and in the frames in it, where Quick Look shows a spreadsheet's sheet. Every match is
/// marked with the page's highlights, which leave its text and layout as they are, the one shown more strongly, and
/// brought into view. Text the page hides isn't looked in, and a match may run across a change of style in a paragraph
/// but not from one paragraph to the next. Quick Look's web view is its own: without one, nothing is found.
@MainActor
final class WebPageFind: ViewerFinding {
    private let webView: () -> WKWebView?
    private(set) var matchCount = 0
    private(set) var matchIndex: Int?
    private(set) var isFinding = false
    var onFindChange: () -> Void = {}
    /// Each request's number: the answer to one asked before the last is left alone.
    private var generation = 0
    /// Counts the finds and the stops: a find or a step asked before the last of them isn't sent to the page once its
    /// turn comes, as its answer would be left alone, so a word typed a letter at a time while the page loads is
    /// looked for once.
    private var findNumber = 0
    /// How long a find waits for the page to load (`loadWait`).
    private let loadWait: TimeInterval
    /// Web views that showed no page in `loadWait`: Quick Look showed its page in another one. Each is asked at once
    /// from then on while it still shows none, and waited for again once it loads.
    private let neverLoaded = NSHashTable<WKWebView>.weakObjects()
    /// The finds and steps sent to the page, and the waits for its load begun, for a test.
    private(set) var sentCount = 0
    private(set) var waitsBegun = 0

    init(loadWait: TimeInterval = WebPageFind.loadWait, webView: @escaping () -> WKWebView?) {
        self.loadWait = loadWait
        self.webView = webView
    }

    func find(_ text: String) {
        stopFinding()
        guard !text.isEmpty else {
            onFindChange()
            return
        }
        run(["action": "find", "query": text, "colors": FindColors.css])
    }

    func stepMatch(forward: Bool) {
        guard matchCount > 0 else {
            NSSound.beep()
            return
        }
        run(["action": "step", "forward": forward])
    }

    func stopFinding() {
        generation += 1
        findNumber += 1
        matchCount = 0
        matchIndex = nil
        isFinding = false
        guard let webView = webView() else { return }
        _ = call(webView, ["action": "stop"], lapses: false)
    }

    /// The last call to the page's script asked: each waits for the one before it, so the page takes them in the order
    /// they were asked, whatever a load in between holds back.
    private var lastCall: Task<Void, Never>?

    /// Asks the page's script, once the calls asked before have run and the page has loaded: a page still loading has
    /// nothing to find in yet, and would answer that nothing is there. `lapses`: a find or a step, which isn't sent
    /// once a find or a stop was asked after it; a stop is always sent, in its turn.
    /// Its answer: how many matches there are, and the one shown (-1 for none).
    private func call(_ webView: WKWebView, _ arguments: [String: Any], lapses: Bool = true) -> Task<
        (count: Int, index: Int), Never
    > {
        let previous = lastCall
        let number = findNumber
        let call = Task { [weak self] () -> (count: Int, index: Int) in
            await previous?.value
            @MainActor func lapsed() -> Bool {
                guard lapses else { return false }
                return self?.findNumber != number
            }
            guard !lapsed() else { return (0, -1) }
            await self?.loaded(webView)
            guard !lapsed() else { return (0, -1) }
            if lapses { self?.sentCount += 1 }
            let answer = try? await QuickLookPageScript.call(webView, arguments)
            return (
                (answer?["count"] as? NSNumber)?.intValue ?? 0, (answer?["index"] as? NSNumber)?.intValue ?? -1
            )
        }
        lastCall = Task { _ = await call.value }
        return call
    }

    /// Waits until `web` shows a page, at most `loadWait`; at once for a web view that showed none in that time
    /// before and still shows none, rather than once for each call.
    private func loaded(_ web: WKWebView) async {
        if !web.isLoading, web.url == nil, neverLoaded.contains(web) { return }
        if web.isLoading || web.url == nil { waitsBegun += 1 }
        if await Self.loaded(web, within: loadWait) {
            neverLoaded.remove(web)
        } else {
            neverLoaded.add(web)
        }
    }

    private func run(_ arguments: [String: Any]) {
        generation += 1
        let number = generation
        guard let webView = webView() else {
            isFinding = false
            onFindChange()
            return
        }
        isFinding = true
        onFindChange()
        let call = call(webView, arguments)
        Task { [weak self] in
            let answer = await call.value
            guard let self, number == self.generation else { return }
            self.matchCount = answer.count
            self.matchIndex = answer.index >= 0 ? answer.index : nil
            self.isFinding = false
            self.onFindChange()
        }
    }

    /// Waits until `web` shows a page: its load has begun and ended. At most `wait`, after which it is asked as it is:
    /// a page Quick Look shows in a new web view leaves this one never loading. True when it shows a page.
    static func loaded(_ web: WKWebView, within wait: TimeInterval) async -> Bool {
        guard web.isLoading || web.url == nil else { return true }
        return await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            let load = LoadWait(done)
            load.observation = web.observe(\.isLoading) { web, _ in
                MainActor.assumeIsolated { if !web.isLoading, web.url != nil { load.end(loaded: true) } }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak web] in
                MainActor.assumeIsolated { load.end(loaded: web.map { !$0.isLoading && $0.url != nil } ?? false) }
            }
        }
    }

    static let loadWait: TimeInterval = 10

    /// One wait for a page's load, ended once, by the load or by the time running out.
    @MainActor
    private final class LoadWait {
        private var done: CheckedContinuation<Bool, Never>?
        var observation: NSKeyValueObservation?

        init(_ done: CheckedContinuation<Bool, Never>) { self.done = done }

        func end(loaded: Bool) {
            observation?.invalidate()
            observation = nil
            done?.resume(returning: loaded)
            done = nil
        }
    }
}
