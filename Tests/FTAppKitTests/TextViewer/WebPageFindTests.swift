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
