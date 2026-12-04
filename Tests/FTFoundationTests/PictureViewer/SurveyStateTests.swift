import Foundation
import Testing

@testable import FTFoundation

struct SurveyStateTests {
    private let chosen = (1...9).map { "/s/\($0).jpg" }

    // The first six chosen show, the first active; the bar's count says how many were chosen.
    @Test func theFirstSixShowAndTheRestAreCounted() {
        let state = SurveyState(chosen: chosen)
        #expect(state.paths == Array(chosen.prefix(6)) && state.activePath == "/s/1.jpg")
        #expect(state.leftOut == 3 && state.chosenCount == 9)
    }

    // The arrows move the active picture, stopping at the ends; up and down go to the picture across in the next row.
    @Test func theArrowsMoveTheActivePicture() {
        var state = SurveyState(chosen: chosen)
        state.step(-1)
        #expect(state.active == 0)
        state.step(1)
        state.step(1)
        #expect(state.active == 2)
        state.stepRow(true, rows: [3, 3])
        #expect(state.active == 5)
        state.stepRow(true, rows: [3, 3])
        #expect(state.active == 5)
        state.activate(4)
        state.stepRow(false, rows: [3, 3])
        #expect(state.active == 1)
        // From the middle of a row of three to a row of two: the nearer place across.
        state.stepRow(true, rows: [3, 2])
        #expect(state.active == 3 || state.active == 4)
    }

    // Taking the active picture out makes the next active, or the one before at the end, down to none; one taken out
    // and put back (Undo of a Move to Trash) comes back to its place, active.
    @Test func takingOutAndPuttingBack() {
        var state = SurveyState(chosen: Array(chosen.prefix(4)))
        state.activate(1)
        #expect(state.takeOutActive() == "/s/2.jpg")
        #expect(state.paths == ["/s/1.jpg", "/s/3.jpg", "/s/4.jpg"] && state.activePath == "/s/3.jpg")
        state.activate(2)
        #expect(state.takeOutActive() == "/s/4.jpg")
        #expect(state.activePath == "/s/3.jpg")
        state.putBack("/s/2.jpg")
        #expect(state.paths == ["/s/1.jpg", "/s/2.jpg", "/s/3.jpg"] && state.activePath == "/s/2.jpg")
        // A file gone elsewhere goes too, the active one kept.
        state.takeOut("/s/1.jpg")
        #expect(state.paths == ["/s/2.jpg", "/s/3.jpg"] && state.activePath == "/s/2.jpg")
        state.takeOutActive()
        state.takeOutActive()
        #expect(state.paths.isEmpty && state.activePath == nil && state.takeOutActive() == nil)
        // Never put back what wasn't chosen.
        state.putBack("/elsewhere.jpg")
        #expect(state.paths.isEmpty)
    }

}

/// Survey grown and shrunk in the viewer, as a list's selection is: ⇧→ and ⇧← move the lead away from the anchor or
/// back toward it, a ⇧-click makes the run from the anchor Survey, a ⌘-click puts one picture in or takes it out.
struct SurveyGrowthTests {
    /// The pictures stepped through, in the list's order: other kinds of file are never among them.
    private static let pictures = (0...9).map { "/s/\($0).jpg" }

    private func p(_ index: Int) -> String { Self.pictures[index] }

    /// A Survey changed one step at a time, held by reference so `#expect` can check each step's answer.
    private final class Survey {
        var state: SurveyState
        var pictures = SurveyGrowthTests.pictures

        init(_ state: SurveyState) { self.state = state }

        var paths: [String] { state.paths }
        var active: String? { state.activePath }

        func right() -> Bool { state.apply(.extend(forward: true), pictures: pictures) }
        func left() -> Bool { state.apply(.extend(forward: false), pictures: pictures) }
        func toggle(_ path: String) -> Bool { state.apply(.toggle(path), pictures: pictures) }
        func extend(to path: String) -> Bool { state.apply(.extendTo(path), pictures: pictures) }
        func times(_ count: Int, _ step: () -> Bool) -> Bool { (0..<count).allSatisfy { _ in step() } }
    }

    private func grown(from index: Int) throws -> Survey {
        Survey(
            try #require(
                SurveyState(growingFrom: [p(index)], anchor: p(index), lead: p(index), pictures: Self.pictures)))
    }

    // From the picture shown, ⇧→ brings the next one in, active, up to six; a seventh is refused and nothing changes.
    // ⇧← then takes the last one added back out, down to the picture grown from, and past it grows the other way.
    @Test func shiftArrowsGrowAwayFromTheAnchorAndShrinkBackTowardIt() throws {
        let survey = try grown(from: 3)
        #expect(survey.state.grewInViewer && survey.paths == [p(3)] && survey.active == p(3))
        #expect(survey.right())
        #expect(survey.paths == [p(3), p(4)] && survey.active == p(4))
        #expect(survey.state.anchor == p(3) && survey.state.lead == p(4))
        #expect(survey.times(4, survey.right))
        #expect(survey.paths == (3...8).map(p) && survey.active == p(8))
        let six = survey.state
        #expect(!survey.right() && survey.state == six)
        #expect(survey.left())
        #expect(survey.paths == (3...7).map(p) && survey.active == p(7) && survey.state.lead == p(7))
        #expect(survey.times(4, survey.left))
        #expect(survey.paths == [p(3)] && survey.state.lead == p(3))
        // Past the anchor, the other way.
        #expect(survey.left())
        #expect(survey.paths == [p(2), p(3)] && survey.active == p(2) && survey.state.anchor == p(3))
        #expect(survey.right())
        #expect(survey.paths == [p(3)] && survey.active == p(3))
    }

    // At either end of the pictures there is nothing to bring in.
    @Test func theEndsOfThePicturesAreRefused() throws {
        let last = try grown(from: 9)
        #expect(!last.right() && last.paths == [p(9)])
        let first = try grown(from: 0)
        #expect(!first.left() && first.paths == [p(0)])
        #expect(first.right() && first.paths == [p(0), p(1)])
    }

    // From Compare the select is the anchor and the candidate the end that moves: ⇧→ makes the two three; with the
    // candidate before the select, ⇧→ takes the candidate out, the select left alone, and ⇧← grows past it.
    @Test func compareGrowsFromItsSelectAndCandidate() throws {
        let after = Survey(
            try #require(SurveyState(growingFrom: [p(2), p(3)], anchor: p(2), lead: p(3), pictures: Self.pictures)))
        #expect(after.active == p(3))
        #expect(after.right() && after.paths == [p(2), p(3), p(4)] && after.active == p(4))
        let compared = try #require(
            SurveyState(growingFrom: [p(5), p(4)], anchor: p(5), lead: p(4), pictures: Self.pictures))
        #expect(compared.paths == [p(4), p(5)] && compared.activePath == p(4))
        let toward = Survey(compared)
        #expect(toward.right() && toward.paths == [p(5)])
        let away = Survey(compared)
        #expect(away.left() && away.paths == [p(3), p(4), p(5)] && away.active == p(3))
    }

    // Nothing to grow from: the anchor or the lead not among what is shown, or a picture shown not among the
    // pictures stepped through (a file that isn't a picture, or one gone from the list).
    @Test func growingNeedsWhatIsShownAmongThePictures() {
        let pictures = Self.pictures
        #expect(SurveyState(growingFrom: [p(1)], anchor: p(2), lead: p(1), pictures: pictures) == nil)
        #expect(SurveyState(growingFrom: [p(1)], anchor: p(1), lead: p(2), pictures: pictures) == nil)
        let note = "/s/note.txt"
        #expect(SurveyState(growingFrom: [note], anchor: note, lead: note, pictures: pictures) == nil)
        #expect(SurveyState(growingFrom: [], anchor: p(1), lead: p(1), pictures: pictures) == nil)
    }

    // A Survey opened from the list stands as if chosen from its first picture to its last with ⇧: ⇧→ goes on after
    // the last, ⇧← takes the last out. A picture put in by hand ends the bar's "6 of 10".
    @Test func aSurveyOfTheListGrowsFromItsLastPicture() {
        let three = Survey(SurveyState(chosen: [p(1), p(2), p(3)]))
        #expect(!three.state.grewInViewer && three.state.anchor == p(1) && three.state.lead == p(3))
        #expect(three.right() && three.paths == (1...4).map(p))
        #expect(three.times(2, three.left) && three.paths == [p(1), p(2)])
        let ten = Survey(SurveyState(chosen: Self.pictures))
        #expect(ten.state.leftOut == 4 && ten.state.chosenCount == 10)
        ten.state.activate(5)
        ten.state.takeOutActive()
        #expect(ten.state.leftOut == 4 && ten.state.lead == p(4))
        #expect(ten.right() && ten.paths == (0...5).map(p) && ten.state.leftOut == 0)
    }

    // ⌫ in the middle leaves a gap that ⇧→ and ⇧← don't fill: ⇧→ brings in the next picture past the end, and ⇧←
    // takes the ends back over the gap.
    @Test func aPictureTakenOutIsNotBroughtBackByTheArrows() throws {
        let survey = try grown(from: 3)
        #expect(survey.times(3, survey.right))
        survey.state.activate(1)
        #expect(survey.state.takeOutActive() == p(4))
        #expect(survey.paths == [p(3), p(5), p(6)] && survey.state.anchor == p(3) && survey.state.lead == p(6))
        let forward = Survey(survey.state)
        #expect(forward.right() && forward.paths == [p(3), p(5), p(6), p(7)])
        #expect(survey.left() && survey.state.lead == p(5))
        #expect(survey.left() && survey.paths == [p(3)] && survey.state.lead == p(3))
    }

    // An end taken out (⌫, a file moved to the Trash or hidden) moves in toward the other: the lead to the picture
    // beside it toward the anchor, the anchor to the one beside it toward the lead, both to the active picture.
    @Test func anEndTakenOutMovesIn() throws {
        let lead = try grown(from: 3)
        #expect(lead.times(3, lead.right))
        #expect(lead.state.takeOutActive() == p(6))
        #expect(lead.paths == [p(3), p(4), p(5)] && lead.state.lead == p(5) && lead.active == p(5))
        #expect(lead.left() && lead.paths == [p(3), p(4)])

        let anchor = try grown(from: 3)
        #expect(anchor.times(3, anchor.right))
        anchor.state.takeOut(p(3))
        #expect(anchor.paths == [p(4), p(5), p(6)] && anchor.state.anchor == p(4) && anchor.state.lead == p(6))
        #expect(anchor.active == p(6))
        #expect(anchor.left() && anchor.paths == [p(4), p(5)])

        // Grown leftward the lead is the first picture: taken out, the lead moves right, toward the anchor.
        let left = try grown(from: 6)
        #expect(left.times(2, left.left))
        left.state.takeOut(p(4))
        #expect(left.paths == [p(5), p(6)] && left.state.lead == p(5) && left.state.anchor == p(6))

        // Both ends one picture: the active picture becomes both.
        let both = try grown(from: 3)
        #expect(both.right() && both.toggle(p(8)))
        #expect(both.state.anchor == p(8) && both.state.lead == p(8))
        both.state.takeOut(p(8))
        #expect(both.paths == [p(3), p(4)] && both.active == p(4))
        #expect(both.state.anchor == p(4) && both.state.lead == p(4))
    }

    // A ⌘-click puts a picture in, active and the anchor from then on, or takes one out; a seventh, the last one, and
    // a file that isn't among the pictures are refused.
    @Test func aCommandClickPutsInOrTakesOut() throws {
        let survey = try grown(from: 3)
        #expect(survey.toggle(p(7)))
        #expect(survey.paths == [p(3), p(7)] && survey.active == p(7) && survey.state.anchor == p(7))
        // ⇧→ goes on from the picture ⌘-clicked in.
        #expect(survey.right() && survey.paths == [p(3), p(7), p(8)])
        // Out again: the active one stays active.
        survey.state.activate(0)
        #expect(survey.toggle(p(7)) && survey.paths == [p(3), p(8)] && survey.active == p(3))
        #expect(!survey.toggle("/s/note.txt"))
        #expect(survey.toggle(p(3)) && survey.paths == [p(8)])
        #expect(!survey.toggle(p(8)) && survey.paths == [p(8)])
        #expect([0, 1, 2, 4, 5].allSatisfy { survey.toggle(p($0)) } && survey.paths.count == 6)
        #expect(!survey.toggle(p(9)) && survey.paths.count == 6)
    }

    // A ⇧-click makes the run from the anchor to the picture clicked Survey: longer, shorter or the other way; the
    // pictures ⌘-clicked in apart from the run stay; more than six is refused, nothing changed.
    @Test func aShiftClickMakesTheRunFromTheAnchor() throws {
        let survey = try grown(from: 3)
        #expect(survey.extend(to: p(6)))
        #expect(survey.paths == (3...6).map(p) && survey.active == p(6) && survey.state.lead == p(6))
        #expect(survey.extend(to: p(4)) && survey.paths == [p(3), p(4)])
        #expect(survey.extend(to: p(1)) && survey.paths == (1...3).map(p))
        let before = survey.state
        #expect(!survey.extend(to: p(9)) && survey.state == before)
        #expect(!survey.extend(to: "/s/note.txt") && survey.state == before)

        let kept = try grown(from: 1)
        #expect(kept.toggle(p(7)) && kept.extend(to: p(5)))
        #expect(kept.paths == [p(1), p(5), p(6), p(7)] && kept.active == p(5) && kept.state.anchor == p(7))
    }

    // One of Survey's own gone from the pictures (a list changed and Survey not told yet) leaves nothing sure to step
    // from: the change is refused.
    @Test func aPictureGoneFromTheListRefusesTheChange() throws {
        let survey = try grown(from: 3)
        #expect(survey.right())
        survey.pictures = Self.pictures.filter { $0 != p(4) }
        let before = survey.state
        #expect(!survey.right() && !survey.toggle(p(8)) && survey.state == before)
    }

    // A picture moved to the Trash and brought back comes back to its place among those grown, whichever way they
    // grew.
    @Test func aPicturePutBackFindsItsPlaceAmongThoseGrown() throws {
        let right = try grown(from: 3)
        #expect(right.times(2, right.right))
        right.state.takeOut(p(4))
        right.pictures = Self.pictures.filter { $0 != p(4) }
        #expect(right.right() && right.paths == [p(3), p(5), p(6)])
        right.state.putBack(p(4))
        #expect(right.paths == [p(3), p(4), p(5), p(6)] && right.active == p(4))

        let left = try grown(from: 3)
        #expect(left.times(2, left.left))
        left.state.takeOut(p(2))
        left.state.putBack(p(2))
        #expect(left.paths == [p(1), p(2), p(3)])
    }

    // Undo of a picture moved to the Trash from a Survey grown back to six since keeps it out: never seven.
    @Test func aPicturePutBackIntoSixStaysOut() throws {
        let survey = try grown(from: 3)
        #expect(survey.times(5, survey.right) && survey.paths.count == 6)
        survey.state.takeOut(p(5))
        survey.pictures = Self.pictures.filter { $0 != p(5) }
        #expect(survey.right() && survey.paths == [p(3), p(4), p(6), p(7), p(8), p(9)])
        survey.state.putBack(p(5))
        #expect(survey.paths == [p(3), p(4), p(6), p(7), p(8), p(9)])
    }

    // An end put back is that end again: the lead put back is the one ⇧← takes out next, the anchor put back the
    // picture ⇧← shrinks toward.
    @Test func anEndPutBackIsThatEndAgain() throws {
        let lead = try grown(from: 3)
        #expect(lead.times(2, lead.right))
        lead.state.takeOut(p(5))
        #expect(lead.state.lead == p(4))
        lead.state.putBack(p(5))
        #expect(lead.state.lead == p(5) && lead.active == p(5))
        #expect(lead.left() && lead.paths == [p(3), p(4)])

        let anchor = try grown(from: 3)
        #expect(anchor.times(2, anchor.right))
        anchor.state.takeOut(p(3))
        #expect(anchor.state.anchor == p(4))
        anchor.state.putBack(p(3))
        #expect(anchor.state.anchor == p(3) && anchor.state.lead == p(5))
        #expect(anchor.times(2, anchor.left) && anchor.paths == [p(3)])

        // One put back between the ends changes neither.
        let middle = try grown(from: 3)
        #expect(middle.times(2, middle.right))
        middle.state.takeOut(p(4))
        middle.state.putBack(p(4))
        #expect(middle.state.anchor == p(3) && middle.state.lead == p(5))
    }

    // Two names that differ only in how their accent is stored are two pictures, told apart by their bytes: taken out,
    // put back, grown among and ⌘-clicked as two, never one for the other.
    @Test func twoSpellingsOfOneNameAreTwoPictures() throws {
        let composed = "/s/\u{E9}t\u{E9}.jpg"
        let decomposed = "/s/e\u{301}te\u{301}.jpg"
        #expect(composed == decomposed, "String's == takes them for one")
        func same(_ one: String?, _ other: String) -> Bool { one?.utf8.elementsEqual(other.utf8) == true }
        let pictures = [composed, decomposed, "/s/z.jpg"]
        var survey = SurveyState(chosen: pictures)
        #expect(survey.shows(decomposed) && survey.place(of: decomposed) == 1)
        survey.takeOut(decomposed)
        #expect(survey.paths.count == 2 && survey.shows(composed) && !survey.shows(decomposed))
        #expect(same(survey.paths.first, composed))
        survey.putBack(decomposed)
        #expect(survey.paths.count == 3 && survey.place(of: decomposed) == 1 && same(survey.activePath, decomposed))
        // A ⌘-click on one spelling takes out that one alone.
        let toggled = survey.apply(.toggle(composed), pictures: pictures)
        #expect(toggled && survey.paths.count == 2 && survey.shows(decomposed) && !survey.shows(composed))
        // Grown from one spelling: the next picture is the other spelling, not passed over as the same one.
        let grown = Survey(
            try #require(SurveyState(growingFrom: [composed], anchor: composed, lead: composed, pictures: pictures)))
        grown.pictures = pictures
        #expect(grown.right() && grown.paths.count == 2 && same(grown.active, decomposed))
        // Equal only when spelled the same.
        #expect(SurveyState(chosen: [composed, "/s/z.jpg"]) != SurveyState(chosen: [decomposed, "/s/z.jpg"]))
    }

    // A picture of Survey's renamed or moved by File Trail: Survey goes on with it where it is now, its ends and its
    // place among those chosen kept, so one taken out and put back finds its place.
    @Test func picturesFollowTheirFiles() {
        var survey = SurveyState(chosen: [p(1), p(2), p(3)])
        survey.takeOut(p(2))
        survey.follow { $0 == p(2) ? "/s/two.jpg" : $0 == p(3) ? "/t/3.jpg" : $0 }
        #expect(survey.paths == [p(1), "/t/3.jpg"] && survey.lead == "/t/3.jpg" && survey.anchor == p(1))
        survey.putBack("/s/two.jpg")
        #expect(survey.paths == [p(1), "/s/two.jpg", "/t/3.jpg"])
    }
}
