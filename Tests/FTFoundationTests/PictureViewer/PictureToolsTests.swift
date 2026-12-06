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
        #expect(TextViewerSettings().rawFiles == RawFilesOptions(show: .embeddedThenRaw))
    }

    // Saved and read back; what isn't understood takes its default.
    @Test func theToolsAndTheRawSettingAreSavedAndReadBack() throws {
        var settings = TextViewerSettings()
        settings.pictureTools.histogram = true
        settings.pictureTools.filmstrip = false
        settings.pictureTools.navigator = false
        settings.rawFiles = RawFilesOptions(show: .rawOnly, savedEdits: true)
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
        #expect(read.rawFiles == RawFilesOptions())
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

    // No pointer tool at first, so a Mac that never turns Live Text on never analyzes a picture; one at a time, each
    // turning the one before off (the owner, 2026-12-06); kept with the other tools, but on a line of its own in Tab
    // View Options and Folder View Options, not in the Picture Tools pull-down. T is Live Text's, M Select Area's, and
    // the Zoom tool has no key.
    @Test func pointerToolIsOneAtATimeAndKept() throws {
        let shown = PictureToolsShown()
        #expect(shown.pointer == .none)
        #expect(![PictureTool.zoomTool, .selectArea, .liveText].contains { shown[$0] })
        var on = shown
        on[.zoomTool] = true
        #expect(on.pointer == .zoom && on[.zoomTool])
        // Another turns the one on off; turning off one that isn't on changes nothing.
        on[.selectArea] = true
        #expect(on.pointer == .selectArea && !on[.zoomTool] && on[.selectArea])
        on[.liveText] = false
        #expect(on.pointer == .selectArea)
        on[.selectArea] = false
        #expect(on.pointer == .none)
        on[.liveText] = true
        #expect(on.pointer == .liveText)
        // Saved and read back, both ways the app reads settings.
        for pointer in PointerTool.allCases {
            var each = shown
            each.pointer = pointer
            let data = try JSONEncoder().encode(each)
            #expect(try JSONDecoder().decode(PictureToolsShown.self, from: data) == each)
            #expect(PictureToolsShown.sanitize(try JSONDecoder().decode(JSONNode.self, from: data)) == each)
        }
        // The pull-down lists the tools that stay on, never a pointer tool.
        let titles = PictureToolsShown.rows.map(\.title)
        #expect(!titles.contains("Live Text") && !titles.contains("Zoom Tool") && !titles.contains("Select Area"))
        #expect(on.summary.contains("live text") && !shown.summary.contains("live text"))
        var zoom = shown
        zoom.pointer = .zoom
        #expect(zoom.summary == "filmstrip, navigator, sync, zoom tool")
        // A pane's change of the pointer tool reaches the app's, the tools another pane turned on meanwhile kept; a change
        // of another tool leaves the app's pointer tool as it is.
        var app = shown
        app.focusPoint = true
        #expect(on.changes(from: shown, appliedTo: app).pointer == .liveText)
        #expect(on.changes(from: shown, appliedTo: app).focusPoint)
        app.pointer = .zoom
        var histogram = shown
        histogram.histogram = true
        #expect(histogram.changes(from: shown, appliedTo: app).pointer == .zoom)
        #expect(PictureTool.zoomTool.symbol == "plus.magnifyingglass")
        #expect(PictureTool.selectArea.symbol == "rectangle.dashed")
        #expect(PictureTool.liveText.symbol == "text.viewfinder")
        #expect(PointerTool.allCases.compactMap(\.tool).allSatisfy { $0.pointer?.tool == $0 })
        #expect(PointerTool.allCases.map(\.label) == ["None", "Zoom", "Select Area", "Live Text"])
        let resolved = ShortcutCommands.defaultResolved
        #expect(resolved.viewerCommand(pressed: "T") == .viewerLiveText)
        #expect(resolved.viewerCommand(pressed: "M") == .viewerSelectArea)
        #expect(ShortcutCommands.definition(.viewerZoomTool).defaults.isEmpty)
    }

    // Copy Text in Picture is gone (the owner, 2026-12-06: Select All then Copy does what it did): no command, and a
    // key given to it in Settings → Shortcuts is let go as the settings are read, the keys of the others kept.
    @Test func copyTextInPictureIsGoneAndItsKeyLetGo() {
        #expect(ShortcutCommandID(rawValue: "viewerCopyPictureText") == nil)
        #expect(!ShortcutCommands.all.contains { $0.label == "Copy Text in Picture" })
        let saved = ShortcutCommands.sanitizeOverrides(
            .object([
                "viewerCopyPictureText": .array([.string("Cmd+K")]), "viewerZoomTool": .array([.string("Shift+M")]),
            ]))
        #expect(saved == ["viewerZoomTool": ["Shift+M"]])
    }

    // Settings saved before the pointer tools said Live Text on or off: on is Live Text still, off no pointer tool, and
    // a pointer tool a later version adds is none; one saved with neither takes the defaults given.
    @Test func pointerToolIsReadFromLiveTextSavedBefore() throws {
        func decoded(_ json: String) throws -> PictureToolsShown {
            try JSONDecoder().decode(PictureToolsShown.self, from: Data(json.utf8))
        }
        func sanitized(_ json: String, defaults: PictureToolsShown = PictureToolsShown()) throws -> PictureToolsShown {
            PictureToolsShown.sanitize(
                try JSONDecoder().decode(JSONNode.self, from: Data(json.utf8)), defaults: defaults)
        }
        let before = try decoded(#"{"histogram":true,"focusPoint":true,"scores":false,"info":true}"#)
        #expect(before.histogram && before.focusPoint && before.info && before.pointer == .none && before.filmstrip)
        #expect(try decoded(#"{"liveText":true}"#).pointer == .liveText)
        #expect(try decoded(#"{"liveText":false}"#).pointer == .none)
        #expect(try decoded(#"{"liveText":true,"pointer":"zoom"}"#).pointer == .zoom)
        #expect(try decoded(#"{"pointer":"lasso"}"#).pointer == .none)
        #expect(try sanitized(#"{"liveText":true}"#).pointer == .liveText)
        #expect(try sanitized(#"{"pointer":"selectArea","liveText":true}"#).pointer == .selectArea)
        #expect(try sanitized(#"{"pointer":7}"#).pointer == .none)
        var zoom = PictureToolsShown()
        zoom.pointer = .zoom
        #expect(try sanitized(#"{"histogram":true}"#, defaults: zoom).pointer == .zoom)
        #expect(try sanitized(#"{"liveText":false}"#, defaults: zoom).pointer == .none)
        // An earlier version's written Live Text isn't written again: the pointer tool says it.
        let written = try JSONDecoder().decode(
            JSONNode.self, from: JSONEncoder().encode(try decoded(#"{"liveText":true}"#)))
        #expect(written.object?["liveText"] == nil && written.object?["pointer"]?.string == "liveText")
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
