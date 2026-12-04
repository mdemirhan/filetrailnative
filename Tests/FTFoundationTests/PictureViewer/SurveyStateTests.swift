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

    // Choosing a picture by its place keeps to the pictures shown; a place past them changes nothing.
    @Test func activateKeepsToThePicturesShown() {
        var state = SurveyState(chosen: Array(chosen.prefix(3)))
        state.activate(2)
        #expect(state.activePath == "/s/3.jpg")
        state.activate(5)
        state.activate(-1)
        #expect(state.active == 2)
        #expect(SurveyState(chosen: []).activePath == nil && SurveyState(chosen: []).chosenCount == 0)
    }

    // Two names that differ only in how their accent is stored are two pictures, told apart by their bytes.
    @Test func twoSpellingsOfOneNameAreTwoPictures() {
        let composed = "/s/\u{E9}t\u{E9}.jpg"
        let decomposed = "/s/e\u{301}te\u{301}.jpg"
        #expect(composed == decomposed, "String's == takes them for one")
        let survey = SurveyState(chosen: [composed, decomposed, "/s/z.jpg"])
        #expect(survey.paths.count == 3)
        #expect(survey.shows(decomposed) && survey.place(of: decomposed) == 1 && survey.place(of: composed) == 0)
        #expect(!SurveyState(chosen: [composed]).shows(decomposed))
        // Equal only when spelled the same.
        #expect(SurveyState(chosen: [composed, "/s/z.jpg"]) != SurveyState(chosen: [decomposed, "/s/z.jpg"]))
    }

    // A picture of Survey's renamed or moved by File Trail: Survey goes on with it where it is now, the active one
    // kept.
    @Test func picturesFollowTheirFiles() {
        var survey = SurveyState(chosen: ["/s/1.jpg", "/s/2.jpg", "/s/3.jpg"])
        survey.activate(1)
        survey.follow { $0 == "/s/2.jpg" ? "/s/two.jpg" : $0 == "/s/3.jpg" ? "/t/3.jpg" : $0 }
        #expect(survey.paths == ["/s/1.jpg", "/s/two.jpg", "/t/3.jpg"] && survey.activePath == "/s/two.jpg")
    }
}
