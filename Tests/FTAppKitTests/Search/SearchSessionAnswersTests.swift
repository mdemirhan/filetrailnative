// Results that come late or twice, searches that fail, and what each new search does to the selection
import FTFileSystem
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

/// A runtime whose start or whose answers fail.
@MainActor
private final class FailingSearchEngine: SearchEngine {
    struct Failure: Error, CustomStringConvertible {
        var description: String { "the search is gone" }
    }

    var startFails = false
    var updateFails = false
    private(set) var updates = 0

    func start(_ request: SearchRequest) throws -> String {
        if startFails { throw Failure() }
        return "search-1"
    }

    func update(jobID: String, cursor: Int) throws -> SearchUpdate {
        updates += 1
        if updateFails { throw Failure() }
        return SearchUpdate(
            jobId: jobID, status: .running, items: [], nextCursor: cursor, done: false, truncated: false, error: nil)
    }

    func cancel(jobID: String) {}
}

/// A runtime that finds one picture and, at each look, what lies beside it: the same companion may come twice.
@MainActor
private final class CompanionsEngine: SearchEngine {
    var companions: [[String]] = []
    private var looks = 0

    func start(_ request: SearchRequest) throws -> String { "search-1" }

    func update(jobID: String, cursor: Int) throws -> SearchUpdate {
        try update(jobID: jobID, cursor: cursor, companionCursor: 0)
    }

    func update(jobID: String, cursor: Int, companionCursor: Int) throws -> SearchUpdate {
        let names = companions.indices.contains(looks) ? companions[looks] : []
        looks += 1
        let item = { (name: String) in SearchResults.item(rootPath: "/demo", outputPath: "/demo/" + name) }
        return SearchUpdate(
            jobId: jobID, status: .running, items: cursor == 0 ? [item("IMG.JPG")] : [], nextCursor: 1, done: false,
            truncated: false, error: nil, companions: names.map(item), nextCompanionCursor: looks)
    }

    func cancel(jobID: String) {}
}

@MainActor
@Suite struct SearchSessionAnswersTests {
    let engine = FakeSearchEngine()
    let host = FakeSearchHost()
    let timers = ManualTimers()

    private func session(_ engine: (any SearchEngine)? = nil) -> SearchSession {
        let made = SearchSession(
            preferences: .defaults(), includeHidden: false, engine: engine ?? self.engine, timers: timers)
        made.host = host
        return made
    }

    private func names(_ session: SearchSession) -> [String] { session.shownResults.map(\.name) }

    // Narrowing changes only the committed text; what was selected in the results goes, and the walk, its
    // base text and its results stay.
    @Test func refiningEmptiesTheSelectionAndLeavesTheWalkAlone() {
        engine.finds = { _ in (["source.txt", "sonar.txt"], true, false) }
        let search = session()
        search.updateDraft("so")
        timers.advance(0.4)
        let found = search.results
        let job = search.jobID
        search.noteSelection(.single("/demo/sonar.txt"))
        let applied = host.applied.count
        search.updateDraft("sou")
        timers.advance(SearchTiming.refineDelay)
        #expect(search.committedQuery == "sou")
        #expect(search.baseQuery == "so")
        #expect(search.results == found)
        #expect(search.jobID == job)
        #expect(engine.starts.count == 1)
        #expect(host.applied.count == applied + 1)
        #expect(host.applied.last == .empty)
        #expect(search.cachedSearchSelection == .empty)
    }

    // A new search, an option, a scope and a run again each empty the results' selection, which doesn't
    // come back with them.
    @Test func everyNewSearchEmptiesTheSelection() {
        engine.finds = { _ in (["source.txt"], false, false) }
        let search = session()
        search.updateDraft("so")
        timers.advance(0.4)
        let steps: [(String, () -> Void)] = [
            ("new text", { search.submit("xy") }),
            ("option", { search.setPatternMode(.glob) }),
            ("scope", { search.changeRoot("/Users/demo") }),
            ("run again", { search.rerun() }),
        ]
        for (name, step) in steps {
            search.noteSelection(.single("/demo/source.txt"))
            let applied = host.applied.count
            step()
            #expect(host.applied.count == applied + 1, "\(name)")
            #expect(host.applied.last == .empty, "\(name)")
            #expect(search.cachedSearchSelection == .empty, "\(name)")
        }
    }

    // A result kept from before that the new walk finds again is listed once.
    @Test func aKeptResultFoundAgainIsListedOnce() {
        engine.finds = { request in
            request.query == "so"
                ? (["source.txt", "sonar.txt"], false, true) : (["source.txt", "soup.md"], false, false)
        }
        let search = session()
        search.updateDraft("so")
        timers.advance(0.4)
        search.updateDraft("sou")
        timers.advance(0.4)
        #expect(engine.starts.count == 2)
        #expect(names(search).sorted() == ["soup.md", "source.txt"])
    }

    // A kept result is told from the new walk's by its path's bytes: its accent twin, another file beside it, is
    // listed too.
    @Test func aKeptResultsAccentTwinIsListedToo() {
        let composed = "souffl\u{E9}.txt"
        let decomposed = "souffle\u{301}.txt"
        engine.finds = { request in
            request.query == "so" ? ([composed], false, true) : ([composed, decomposed], false, false)
        }
        let search = session()
        search.updateDraft("so")
        timers.advance(0.4)
        search.updateDraft("sou")
        timers.advance(0.4)
        #expect(engine.starts.count == 2)
        #expect(
            names(search).map { Array($0.utf8) }.sorted { $0.lexicographicallyPrecedes($1) }
                == [composed, decomposed].map { Array($0.utf8) }.sorted { $0.lexicographicallyPrecedes($1) })
    }

    // What is found beside the results is kept once, though a later look brings it again; two spellings of one name
    // are two files, each kept.
    @Test func aCompanionFoundAgainIsKeptOnceAndItsAccentTwinToo() {
        let composed = "Caf\u{E9}.xmp"
        let decomposed = "Cafe\u{301}.xmp"
        let companions = CompanionsEngine()
        companions.companions = [[composed], [composed, decomposed], [decomposed]]
        let search = session(companions)
        search.submit("IMG")
        for _ in 0..<5 { timers.advance(SearchTiming.pollInterval) }
        let names = search.resultCompanions.map { Array($0.name.utf8) }
        #expect(names.count == 2)
        #expect(Set(names) == [Array(composed.utf8), Array(decomposed.utf8)])
    }

    // A search that can't start ends in an error with its message.
    @Test func aSearchThatCantStartEndsInAnError() {
        let failing = FailingSearchEngine()
        failing.startFails = true
        let search = session(failing)
        search.submit("so")
        #expect(search.status == .error)
        #expect(search.error == "the search is gone")
        #expect(search.jobID == nil)
        timers.advance(1)
        #expect(failing.updates == 0)
    }

    // So does one whose answer fails, and it isn't asked again.
    @Test func aSearchWhoseAnswerFailsEndsInAnError() {
        let failing = FailingSearchEngine()
        let search = session(failing)
        search.submit("so")
        #expect(search.status == .running)
        timers.advance(0.12)
        let asked = failing.updates
        #expect(asked >= 2)
        failing.updateFails = true
        timers.advance(0.12)
        #expect(failing.updates == asked + 1)
        #expect(search.status == .error)
        #expect(search.error == "the search is gone")
        #expect(search.jobID == nil)
        timers.advance(1)
        #expect(failing.updates == asked + 1)
    }

    // Starting a search cancels the one still walking, and what that one finds
    // afterwards reaches nothing: not asked about, not shown.
    @Test func aRunningSearchIsLetGoWhenAnotherStarts() {
        engine.finds = { _ in ([], true, false) }
        let search = session()
        search.updateDraft("so")
        timers.advance(0.4)
        let first = engine.lastJobID
        search.updateDraft("xy")
        timers.advance(0.4)
        let second = engine.lastJobID
        #expect(first != second)
        #expect(engine.cancels == [first])
        #expect(search.jobID == second)

        let asked = engine.updates.filter { $0.jobID == first }.count
        engine.progress(first, add: ["late.txt"], finish: true)
        timers.advance(0.12)
        #expect(engine.updates.filter { $0.jobID == first }.count == asked)
        #expect(names(search).isEmpty)
        #expect(search.isRunning)
        engine.progress(second, add: ["xylo.txt"], finish: true)
        timers.advance(0.12)
        #expect(names(search) == ["xylo.txt"])
    }
}
