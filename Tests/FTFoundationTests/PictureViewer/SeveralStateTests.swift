import Foundation
import Testing

@testable import FTFoundation

struct SeveralStateTests {
    private func items(_ count: Int) -> [String] { (1...count).map { "/f/\($0).jpg" } }

    // Fewer than two selected is no group: one shows alone, none shows nothing.
    @Test func twoOrMoreMakeAGroup() {
        #expect(SeveralState(selected: [], lead: nil) == nil)
        #expect(SeveralState(selected: ["/f/1.jpg"], lead: "/f/1.jpg") == nil)
        let two = SeveralState(selected: items(2), lead: nil)
        #expect(two?.shown == items(2) && two?.leadPath == "/f/1.jpg" && two?.more == 0)
    }

    // Up to twelve show all; thirteen and more show a page of eleven, "and N more…" the twelfth place.
    @Test func twelvePlacesHoldTwelveOrElevenAndMore() {
        let twelve = try! #require(SeveralState(selected: items(12), lead: "/f/12.jpg"))
        #expect(twelve.shown == items(12) && twelve.more == 0 && twelve.leadShown == 11)
        let thirteen = try! #require(SeveralState(selected: items(13), lead: "/f/1.jpg"))
        #expect(thirteen.shown == Array(items(13).prefix(11)) && thirteen.more == 2)
    }

    // The page is the lead's: pages are eleven items each from the first, the last filled from the end, as full as
    // the others, never a page of two (the owner, 2026-12-05).
    @Test func thePageIsTheLeads() {
        let all = items(25)
        let middle = try! #require(SeveralState(selected: all, lead: "/f/15.jpg"))
        #expect(middle.shown == Array(all[11..<22]) && middle.more == 14 && middle.leadShown == 3)
        let last = try! #require(SeveralState(selected: all, lead: "/f/25.jpg"))
        #expect(last.shown == Array(all[14...]) && last.more == 14 && last.leadShown == 10)
        #expect(last.nextPage == "/f/1.jpg", "round from the last page to the first")
        #expect(middle.nextPage == "/f/23.jpg")
        #expect(SeveralState(selected: all, lead: "/f/23.jpg")?.shown == Array(all[14...]))
    }

    // Thirteen selected: the first eleven while the lead is among them, then the last eleven, "and 2 more…" both
    // times; "and N more…" turns from one to the other and back.
    @Test func thirteenShowElevenEitherWay() {
        let all = items(13)
        let first = try! #require(SeveralState(selected: all, lead: "/f/11.jpg"))
        #expect(first.shown == Array(all.prefix(11)) && first.more == 2)
        let twelfth = try! #require(SeveralState(selected: all, lead: "/f/12.jpg"))
        #expect(twelfth.shown == Array(all.suffix(11)) && twelfth.more == 2 && twelfth.leadShown == 9)
        let thirteenth = try! #require(SeveralState(selected: all, lead: "/f/13.jpg"))
        #expect(thirteenth.shown == Array(all.suffix(11)) && thirteenth.leadShown == 10)
        #expect(first.nextPage == "/f/12.jpg" && thirteenth.nextPage == "/f/1.jpg")
    }

    // ← and → move the lead across every page, stopping at the ends.
    @Test func theLeadStepsAcrossPages() {
        let all = items(14)
        let state = try! #require(SeveralState(selected: all, lead: "/f/11.jpg"))
        #expect(state.lead(by: 1) == "/f/12.jpg" && state.lead(by: -1) == "/f/10.jpg")
        #expect(SeveralState(selected: all, lead: "/f/14.jpg")?.lead(by: 1) == nil)
        #expect(SeveralState(selected: all, lead: "/f/1.jpg")?.lead(by: -1) == nil)
    }

    // ↑ and ↓ go to the place nearest across in the row above or below, never to "and N more…".
    @Test func theLeadStepsByRows() {
        let state = try! #require(SeveralState(selected: items(5), lead: "/f/2.jpg"))
        #expect(state.lead(down: true, rows: [2, 3]) == "/f/5.jpg", "three quarters across, the third below")
        #expect(state.lead(down: false, rows: [2, 3]) == nil)
        let below = try! #require(SeveralState(selected: items(5), lead: "/f/5.jpg"))
        #expect(below.lead(down: false, rows: [2, 3]) == "/f/2.jpg")
        // Eleven and "and 2 more" in rows of 4, 4 and 4: down from the second row's last goes to the eleventh.
        let paged = try! #require(SeveralState(selected: items(13), lead: "/f/8.jpg"))
        #expect(paged.lead(down: true, rows: [4, 4, 4]) == "/f/11.jpg")
        // Rows of 5 and 6 and "and N more…" alone below them: no row of items down from the second.
        let alone = try! #require(SeveralState(selected: items(20), lead: "/f/8.jpg"))
        #expect(alone.lead(down: true, rows: [5, 6, 1]) == nil)
        #expect(alone.lead(down: false, rows: [5, 6, 1]) == "/f/3.jpg")
    }

    // The selection's order is worked out once and kept while neither the selection nor the list changes, and again
    // when either does; paths spelled otherwise (an accent in two parts) are another selection.
    @Test func theOrderIsKeptWhileNothingChanges() {
        let order = SeveralOrder()
        var asked = 0
        var list = ["/f/a.jpg", "/f/b.jpg", "/f/c.jpg", "/f/caf\u{e9}.jpg"]
        func place(_ path: String) -> Int? {
            asked += 1
            return list.firstIndex { $0.utf8.elementsEqual(path.utf8) }
        }
        let selection = ["/f/c.jpg", "/f/a.jpg", "/f/gone.jpg"]
        #expect(order.ordered(selection, in: list, place: place) == ["/f/a.jpg", "/f/c.jpg"])
        let first = asked
        #expect(order.ordered(selection, in: list, place: place) == ["/f/a.jpg", "/f/c.jpg"] && asked == first)
        list.reverse()
        #expect(order.ordered(selection, in: list, place: place) == ["/f/c.jpg", "/f/a.jpg"] && asked > first)
        let composed = ["/f/caf\u{e9}.jpg", "/f/a.jpg"]
        #expect(order.ordered(composed, in: list, place: place) == composed)
        #expect(order.ordered(["/f/cafe\u{301}.jpg", "/f/a.jpg"], in: list, place: place) == ["/f/a.jpg"])
    }

    // A lead that isn't selected leads with the first; paths are told apart by their bytes.
    @Test func theLeadIsFoundByItsBytes() {
        let composed = "/f/caf\u{e9}.jpg"
        let decomposed = "/f/cafe\u{301}.jpg"
        let state = try! #require(SeveralState(selected: [composed, decomposed], lead: decomposed))
        #expect(state.lead == 1 && state.shows(decomposed) && state.shows(composed))
        #expect(SeveralState(selected: [composed, "/f/x.jpg"], lead: "/f/none")?.lead == 0)
    }
}
