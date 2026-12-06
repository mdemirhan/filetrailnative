// How a pane shows RAW files: what it shows, Use Saved Edits and Auto-Adjust, kept and read back
import Foundation
import Testing

@testable import FTFoundation

@Suite struct RawFilesTests {
    // At first: the embedded JPEG then the RAW, nothing applied (the owner, 2026-12-06: both switches off).
    @Test func atFirstTheRawShowsAfterItsJPEGWithNothingApplied() {
        let options = RawFilesOptions()
        #expect(options.show == .embeddedThenRaw && !options.savedEdits && !options.autoAdjust)
        #expect(options.adjustments == .none && options.adjustments.isNone)
        #expect(TextViewerSettings().rawFiles == options)
    }

    // The adjustments follow the switches whatever is shown: one J renders under Embedded JPEG Only is adjusted too.
    @Test func theAdjustmentsFollowTheSwitchesWhateverIsShown() {
        let options = RawFilesOptions(show: .embeddedOnly, savedEdits: true, autoAdjust: false)
        #expect(options.adjustments == RawAdjustments(savedEdits: true, autoAdjust: false))
        #expect(!options.adjustments.isNone)
        #expect(Set(RawAdjustments.every).count == 4 && RawAdjustments.every.first == RawAdjustments.none)
    }

    // Saved and read back whole; an earlier version's choice alone, a string, is what it shows; anything not
    // understood is as at first, part by part.
    @Test func savedReadBackAndAnEarlierChoiceIsWhatItShows() throws {
        let options = RawFilesOptions(show: .rawOnly, savedEdits: true, autoAdjust: true)
        let saved = try JSONDecoder().decode(JSONNode.self, from: JSONEncoder().encode(options))
        #expect(RawFilesOptions.sanitize(saved) == options)
        #expect(try JSONDecoder().decode(RawFilesOptions.self, from: JSONEncoder().encode(options)) == options)
        #expect(RawFilesOptions.sanitize(.string("rawOnly")) == RawFilesOptions(show: .rawOnly))
        #expect(
            try JSONDecoder().decode(RawFilesOptions.self, from: Data(#""embeddedOnly""#.utf8)).show == .embeddedOnly)
        let defaults = RawFilesOptions(show: .rawOnly, savedEdits: true)
        #expect(RawFilesOptions.sanitize(.string("sometimes"), defaults: defaults) == defaults)
        let odd = JSONNode.object(["show": .string("never"), "savedEdits": .string("yes"), "autoAdjust": .bool(true)])
        #expect(RawFilesOptions.sanitize(odd) == RawFilesOptions(autoAdjust: true))
        #expect(RawFilesOptions.sanitize(nil, defaults: defaults) == defaults)
        let partial = try JSONDecoder().decode(RawFilesOptions.self, from: Data(#"{"savedEdits":true}"#.utf8))
        #expect(partial == RawFilesOptions(savedEdits: true))
    }

    // The app's settings read back the earlier string, and settings saved with the switches.
    @Test func theViewerSettingsReadTheEarlierStringAndTheSwitches() {
        let earlier = JSONNode.object(["rawFiles": .string("embeddedOnly")])
        #expect(TextViewerSettings.sanitize(earlier).rawFiles == RawFilesOptions(show: .embeddedOnly))
        let now = JSONNode.object(["rawFiles": .object(["show": .string("rawOnly"), "autoAdjust": .bool(true)])])
        #expect(TextViewerSettings.sanitize(now).rawFiles == RawFilesOptions(show: .rawOnly, autoAdjust: true))
    }

    // A pane's change goes to the app's part by part: a switch another pane turned meanwhile stays as turned there.
    @Test func aPanesChangeGoesToTheAppsPartByPart() {
        let before = RawFilesOptions()
        var mine = before
        mine.savedEdits = true
        let app = RawFilesOptions(show: .rawOnly, autoAdjust: true)
        #expect(
            mine.changes(from: before, appliedTo: app)
                == RawFilesOptions(show: .rawOnly, savedEdits: true, autoAdjust: true))
        #expect(before.changes(from: before, appliedTo: app) == app)
    }

    // The pull-down's title says what is shown and the switches on; Embedded JPEG Only names none, as none applies.
    @Test func theTitleSaysWhatIsShownAndTheSwitchesOn() {
        #expect(RawFilesOptions().title == "JPEG, Then RAW")
        #expect(RawFilesOptions(savedEdits: true, autoAdjust: true).title == "JPEG, Then RAW · Edits, Auto")
        #expect(RawFilesOptions(show: .rawOnly, autoAdjust: true).title == "RAW Only · Auto")
        #expect(RawFilesOptions(show: .rawOnly, savedEdits: true).title == "RAW Only · Edits")
        #expect(RawFilesOptions(show: .embeddedOnly, savedEdits: true, autoAdjust: true).title == "JPEG Only")
        #expect(RawFilesOptions().summary == "embedded JPEG, then RAW")
        #expect(
            RawFilesOptions(show: .rawOnly, savedEdits: true, autoAdjust: true).summary
                == "RAW only, saved edits, auto-adjust")
    }

    // A pane keeps its own, starting from the app's, and its change is written to the app's.
    @Test func aPaneKeepsItsOwnStartingFromTheApps() {
        var preferences = AppPreferences.defaults()
        preferences.textViewerSettings.rawFiles = RawFilesOptions(show: .rawOnly)
        let pane = PaneViewSizes(preferences)
        #expect(pane.rawFiles == RawFilesOptions(show: .rawOnly))
        var changed = pane
        changed.rawFiles.autoAdjust = true
        let next = changed.changes(from: pane, appliedTo: preferences)
        #expect(next.textViewerSettings.rawFiles == RawFilesOptions(show: .rawOnly, autoAdjust: true))
    }

    // A folder's view and a tab view keep them; one saved before they existed keeps none, and the pane's own stay.
    @Test func folderViewsAndTabViewsKeepThem() throws {
        let kept = ViewerKeeps(rawFiles: RawFilesOptions(savedEdits: true))
        let read = try JSONDecoder().decode(ViewerKeeps.self, from: JSONEncoder().encode(kept))
        #expect(read.rawFiles == RawFilesOptions(savedEdits: true))
        #expect(read.look.rawFiles == nil)
        let earlier = try JSONDecoder().decode(ViewerKeeps.self, from: Data(#"{"background":"black"}"#.utf8))
        #expect(earlier.rawFiles == nil)
        let pane = PaneKeeps(rawFiles: RawFilesOptions(show: .rawOnly, autoAdjust: true))
        #expect(!pane.isEmpty)
        let paneRead = try JSONDecoder().decode(PaneKeeps.self, from: JSONEncoder().encode(pane))
        #expect(paneRead.rawFiles == RawFilesOptions(show: .rawOnly, autoAdjust: true))
        #expect(PaneKeeps().rawFiles == nil && PaneKeeps().isEmpty)
    }
}
