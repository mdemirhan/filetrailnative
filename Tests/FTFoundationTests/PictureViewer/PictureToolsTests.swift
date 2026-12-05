// The viewer's picture tools, what the app keeps of them, and their keys of the viewer's own
import Foundation
import Testing

@testable import FTFoundation

@Suite struct PictureToolsTests {
    // The filmstrip and the navigator show at first; the histogram, the warnings and the info don't. Compare isn't
    // kept.
    @Test func theFilmstripShowsAtFirstAndTheRestDont() {
        let shown = TextViewerSettings().pictureTools
        #expect(shown.filmstrip && !shown.histogram && !shown.exposureWarnings && !shown.info)
        #expect(shown.navigator)
        #expect(!shown[.compare])
        var changed = shown
        changed[.compare] = true
        #expect(changed == shown)
        changed[.histogram] = true
        #expect(changed.histogram && changed[.histogram])
        #expect(TextViewerSettings().rawFiles == .embeddedThenRaw)
    }

    // Saved and read back; what isn't understood takes its default.
    @Test func theToolsAndTheRawSettingAreSavedAndReadBack() throws {
        var settings = TextViewerSettings()
        settings.pictureTools.histogram = true
        settings.pictureTools.filmstrip = false
        settings.pictureTools.navigator = false
        settings.rawFiles = .rawOnly
        let saved = try JSONDecoder().decode(JSONNode.self, from: JSONEncoder().encode(settings))
        #expect(TextViewerSettings.sanitize(saved) == settings)
        let odd = JSONNode.object([
            "pictureTools": .object([
                "histogram": .string("yes"), "info": .bool(true), "compare": .bool(true), "navigator": .number(0),
            ]),
            "rawFiles": .string("sometimes"),
        ])
        let read = TextViewerSettings.sanitize(odd)
        #expect(read.pictureTools.info && !read.pictureTools.histogram && read.pictureTools.filmstrip)
        #expect(read.pictureTools.navigator)
        #expect(read.rawFiles == .embeddedThenRaw)
    }

    // The focus point and the scores are off at first, kept with the other tools, and read back off from settings
    // an earlier version saved without them; A, ⇧A and Q are the viewer's own (the owner, 2026-12-05).
    @Test func theFocusPointAndTheScoresAreOffAtFirstAndKept() throws {
        let shown = PictureToolsShown()
        #expect(!shown.focusPoint && !shown.scores && !shown[.focusPoint] && !shown[.scores])
        let before = try JSONDecoder().decode(
            PictureToolsShown.self,
            from: Data(#"{"histogram":true,"exposureWarnings":false,"focusPeaking":true,"info":false}"#.utf8))
        #expect(before.histogram && before.focusPeaking && !before.focusPoint && !before.scores && before.filmstrip)
        var on = shown
        on[.focusPoint] = true
        on[.scores] = true
        let saved = try JSONDecoder().decode(JSONNode.self, from: JSONEncoder().encode(on))
        #expect(PictureToolsShown.sanitize(saved) == on)
        #expect(PictureToolsShown.rows.map(\.title).contains("Focus Point"))
        #expect(PictureToolsShown.rows.map(\.title).contains("Scores"))
        #expect(on.summary.contains("focus point") && on.summary.contains("scores"))
        // A change made in one pane reaches the app's tools, the others' turned on meanwhile kept.
        var app = shown
        app.histogram = true
        #expect(
            on.changes(from: shown, appliedTo: app)
                == {
                    var both = on
                    both.histogram = true
                    return both
                }())
        let resolved = ShortcutCommands.defaultResolved
        #expect(resolved.viewerCommand(pressed: "A") == .viewerFocusPoint)
        #expect(resolved.viewerCommand(pressed: "Shift+A") == .viewerZoomToFocusPoint)
        #expect(resolved.viewerCommand(pressed: "Q") == .viewerScores)
    }

    // Live Text is off at first, so a Mac that never turns it on never analyzes a picture; kept with the other tools,
    // read back off from settings saved before it, listed in Tab View Options after the info. T is the viewer's own,
    // and Copy Text in Picture has no key (the owner, 2026-12-05).
    @Test func liveTextIsOffAtFirstAndKept() throws {
        let shown = PictureToolsShown()
        #expect(!shown.liveText && !shown[.liveText])
        let before = try JSONDecoder().decode(
            PictureToolsShown.self,
            from: Data(#"{"histogram":true,"focusPoint":true,"scores":false,"info":true}"#.utf8))
        #expect(before.histogram && before.focusPoint && before.info && !before.liveText && before.filmstrip)
        var on = shown
        on[.liveText] = true
        #expect(on.liveText)
        let saved = try JSONDecoder().decode(JSONNode.self, from: JSONEncoder().encode(on))
        #expect(PictureToolsShown.sanitize(saved) == on)
        let titles = PictureToolsShown.rows.map(\.title)
        #expect(titles.firstIndex(of: "Live Text") == titles.firstIndex(of: "Info over Picture").map { $0 + 1 })
        #expect(on.summary.contains("live text") && !shown.summary.contains("live text"))
        var app = shown
        app.focusPoint = true
        #expect(on.changes(from: shown, appliedTo: app).liveText && on.changes(from: shown, appliedTo: app).focusPoint)
        #expect(PictureTool.liveText.label == "Live Text" && PictureTool.liveText.symbol == "text.viewfinder")
        let resolved = ShortcutCommands.defaultResolved
        #expect(resolved.viewerCommand(pressed: "T") == .viewerLiveText)
        #expect(ShortcutCommands.definition(.viewerCopyPictureText).defaults.isEmpty)
        #expect(ShortcutCommands.definition(.viewerCopyPictureText).label == "Copy Text in Picture")
    }

    @Test func eachToolHasItsNameSymbolAndCommand() {
        #expect(Set(PictureTool.allCases.map(\.command)).count == PictureTool.allCases.count)
        for tool in PictureTool.allCases {
            #expect(ShortcutCommands.definition(tool.command).group == .viewer)
            #expect(ShortcutCommands.definition(tool.command).label == tool.label)
            #expect(!tool.symbol.isEmpty)
        }
        // The navigator is the Picture menu's, with no button in the default bar and no key at first.
        #expect(ShortcutCommands.definition(.viewerNavigator).group == .viewer)
        #expect(ShortcutCommands.definition(.viewerNavigator).label == "Navigator")
        #expect(ShortcutCommands.definition(.viewerNavigator).defaults.isEmpty)
        #expect(RawFilesShow.embeddedThenRaw.showsEmbedded && RawFilesShow.embeddedThenRaw.rendersRaw)
        #expect(RawFilesShow.embeddedOnly.showsEmbedded && !RawFilesShow.embeddedOnly.rendersRaw)
        #expect(!RawFilesShow.rawOnly.showsEmbedded && RawFilesShow.rawOnly.rendersRaw)
    }

    // Each preview view's background is the window's at first; one an earlier file saved for the app is both views';
    // a background the app doesn't know is the window's. Its commands set the look's background and nothing else.
    @Test func theBackgroundBehindPicturesIsTheWindowsAtFirst() throws {
        #expect(AppPreferences.defaults().previewLooks.grid.background == .window)
        #expect(PictureBackground.allCases == [.window, .neutralGrey, .black])
        let defaults = AppPreferences.defaults()
        let saved = PreferencesSanitizer.sanitize(.object(["pictureBackground": .string("black")]), defaults: defaults)
        #expect(saved.previewLooks.grid.background == .black && saved.previewLooks.rows.background == .black)
        let odd = PreferencesSanitizer.sanitize(.object(["pictureBackground": .string("pink")]), defaults: defaults)
        #expect(odd.previewLooks.grid.background == .window)
        var look = PreviewLooks.defaults.grid
        PreviewLook.apply(.pictureBackgroundNeutralGrey, to: &look)
        #expect(look == PreviewLook(caption: .name, captionPlace: .under, background: .neutralGrey))
    }

    // The viewer's tools have plain letters and ← → as keys, which no other command can have: the list types them.
    @Test func theViewersLettersAndArrowsAreItsOwn() {
        let resolved = ShortcutCommands.defaultResolved
        #expect(resolved.viewerCommand(pressed: "Z") == .viewerZoom)
        #expect(resolved.viewerCommand(pressed: "J") == .viewerRawPreview)
        #expect(resolved.viewerCommand(pressed: "H") == .viewerHistogram)
        #expect(resolved.viewerCommand(pressed: "E") == .viewerExposureWarnings)
        #expect(resolved.viewerCommand(pressed: "I") == .viewerInfo)
        #expect(resolved.viewerCommand(pressed: "C") == .viewerCompare)
        #expect(resolved.viewerCommand(pressed: "R") == .viewerRotateRight)
        #expect(resolved.viewerCommand(pressed: "Shift+R") == .viewerRotateLeft)
        #expect(resolved.viewerCommand(pressed: "Right") == .nextViewerFile)
        #expect(resolved.viewerCommand(pressed: "Left") == .previousViewerFile)
        #expect(resolved.viewerCommand(pressed: "Cmd+Option+]") == .nextViewerFile)
        #expect(resolved.viewerCommand(pressed: "Cmd+S") == .saveViewerFile)
        // The list, the tree and the window never see them as commands: a letter typed filters the list.
        for key in ["Z", "J", "H", "E", "I", "C", "R", "Shift+R", "Right", "Left"] {
            #expect(resolved.command(pressed: key) == nil, "\(key)")
        }
        // Settings says so under them.
        #expect(
            ShortcutSettingsText.hint(.viewerZoom)?.contains("list still filters") == true)
        #expect(ShortcutSettingsText.hint(.nextViewerFile) != nil)
        // ⌥← and ⌥→ are free for the file's own sideways movement, and for the tag keys.
        #expect(resolved.viewerCommand(pressed: "Option+Right") == nil)
        #expect(resolved.viewerCommand(pressed: "Option+Left") == nil)
    }

    // Settings → Shortcuts gives a viewer command a letter or an arrow on its own; never another command, and never
    // Space or ↑ ↓, which move within a file.
    @Test func aViewerCommandMayBeGivenALetterOnItsOwn() {
        let bindings = ShortcutCommands.defaultResolved.bindings
        // F is its own already.
        #expect(ShortcutCommands.checkAssignment(bindings, .viewerFilmstrip, "F") == .unchanged)
        #expect(ShortcutCommands.checkAssignment(bindings, .viewerFilmstrip, "G") == .ok)
        #expect(ShortcutCommands.checkAssignment(bindings, .viewerFilmstrip, "Shift+F") == .ok)
        #expect(ShortcutCommands.checkAssignment(bindings, .viewerFilmstrip, "Z") == .conflict(.viewerZoom))
        #expect(ShortcutCommands.checkAssignment(bindings, .viewerFilmstrip, "Up") == .refused(.needsModifier))
        #expect(
            ShortcutCommands.checkAssignment(bindings, .viewerFilmstrip, "Space") == .refused(.needsCommandOrControl))
        #expect(ShortcutCommands.checkAssignment(bindings, .newTab, "F") == .refused(.needsCommandOrControl))
        #expect(ShortcutCommands.checkAssignment(bindings, .newTab, "Right") == .refused(.needsModifier))
        // Saved, a letter stays the viewer's alone.
        let saved = ShortcutCommands.resolve(["viewerFilmstrip": ["F"], "newTab": ["G"]])
        #expect(saved.bindings[.viewerFilmstrip] == ["F"])
        #expect(saved.viewerCommand(pressed: "F") == .viewerFilmstrip && saved.command(pressed: "F") == nil)
        #expect(saved.bindings[.newTab]?.contains("G") == false)
        #expect(
            ShortcutSettingsText.refusal(.needsModifier, "Up", for: .viewerFilmstrip)
                == "The viewer moves within a file with ↑. Add ⌘, ⌃ or ⌥ to use it as a shortcut.")
    }

    // Tools saved before Sync Pictures existed load whole, Sync Pictures on as at first; one saved off stays off.
    @Test func toolsSavedBeforeSyncLoadWithItOn() throws {
        let old = Data(
            #"{"histogram": true, "exposureWarnings": false, "focusPeaking": false, "info": false, "filmstrip": true, "navigator": true}"#
                .utf8)
        let read = try JSONDecoder().decode(PictureToolsShown.self, from: old)
        #expect(read.histogram && read.sync && read.navigator)
        var off = PictureToolsShown()
        off.sync = false
        let again = try JSONDecoder().decode(PictureToolsShown.self, from: JSONEncoder().encode(off))
        #expect(again == off)
        #expect(PictureToolsShown.sanitize(JSONNode.object(["sync": .bool(false)])).sync == false)
    }
}
