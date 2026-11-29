// Finding in a page Quick Look shows in a web view: a find asked while the page still loads looks in the page once it
// has come, not in the empty one before it
import AppKit
import Testing
import WebKit

@testable import FTAppKit

@MainActor
struct WebPageFindTests {
    @Test func aFindAskedWhileThePageLoadsLooksInThePageThatComes() async throws {
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        web.loadHTMLString("<p>The Lighthouse keeper.</p><p>A l\u{ED}ghthouse in Spain.</p>", baseURL: nil)
        #expect(web.isLoading || web.url == nil)
        let find = WebPageFind { web }
        find.find("lighthouse")
        #expect(find.isFinding)
        #expect(await waitUntil { !find.isFinding }, "still finding")
        #expect(find.matchCount == 2)
        #expect(find.matchIndex == 0)
    }

    // A web view that never shows a page (Quick Look showed it in another): a word typed a letter at a time while the
    // first letter waits is looked for once, the last, and once the wait has run out the next find doesn't wait.
    @Test func aWebViewThatNeverLoadsIsWaitedForOnce() async throws {
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        #expect(!web.isLoading && web.url == nil)
        let wait: TimeInterval = 2
        let find = WebPageFind(loadWait: wait) { web }
        let started = Date()
        for typed in ["l", "li", "lig", "ligh", "light"] { find.find(typed) }
        #expect(await waitUntil(timeout: .seconds(30)) { !find.isFinding }, "still finding")
        // One wait, not one for each letter; and only the last letter's find was sent to the page.
        #expect(Date().timeIntervalSince(started) < wait * 2.5)
        #expect(find.sentCount == 1)
        let again = Date()
        find.find("lighthouse")
        #expect(await waitUntil(timeout: .seconds(30)) { !find.isFinding }, "still finding")
        #expect(Date().timeIntervalSince(again) < wait)
        #expect(find.sentCount == 2)
    }

    // A page already shown is looked in at once.
    @Test func aPageShownIsLookedInAtOnce() async throws {
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        web.loadHTMLString("<p>one lighthouse</p>", baseURL: nil)
        // As long as other tests wait: a busy Mac can take more than the find's own wait to load a page.
        #expect(await waitUntil { !web.isLoading && web.url != nil })
        let find = WebPageFind { web }
        find.find("lighthouse")
        #expect(await waitUntil { !find.isFinding })
        #expect(find.matchCount == 1)
    }
}
