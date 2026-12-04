import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct SettingsWindowTests {
    typealias Kit = SettingsTestKit

    // MARK: The window

    @Test func isAWindowOf800By600ThatIsOpaqueAndNotFullScreenable() throws {
        let (controller, _) = Kit.make()
        let window = try #require(controller.window)
        #expect(window.title == "Settings")
        #expect(window.contentRect(forFrameRect: window.frame).size == NSSize(width: 800, height: 600))
        #expect(window.contentMinSize == NSSize(width: 680, height: 420))
        #expect(window.collectionBehavior.contains(.fullScreenNone))
        #expect(controller.spec.trafficLights == NSPoint(x: 14, y: 16))
        // The page window's background stands behind the page, so the window is never see-through.
        #expect(window.isOpaque)
        #expect(window.backgroundColor == NSColor(controller.model.theme.pageWindowBackground))
    }

    @Test func namesTheSectionOnScreenAboveItWithTheShortcutsSearchBesideTheName() throws {
        let (controller, _) = Kit.make()
        let view = controller.settingsView
        #expect(view.sectionTitles == ["General", "Previews", "Files", "Shortcuts"])
        #expect(texts("settings.title", in: view) == ["General"])
        #expect(views("settings.shortcuts.search", in: view).isEmpty)
        var told: [SettingsTab] = []
        controller.onTabChange = { told.append($0) }
        Kit.click(view.items[3])
        Kit.layout(controller)
        #expect(texts("settings.title", in: view) == ["Shortcuts"])
        #expect(told == [.shortcuts])
        let field = try #require(views("settings.shortcuts.search", in: view).first)
        #expect(field.isDescendant(of: view.header))
        #expect(field.frame.width == 200)
        #expect(view.items.map(\.isCurrent) == [false, false, false, true])
        // Sidebar 196 wide: items 10 in, 52 down, 30 tall and 2 apart; the header is 52 tall.
        #expect(view.sidebar.frame.width == 196)
        #expect(view.items[0].frame == NSRect(x: 10, y: 52, width: 175, height: 30))
        #expect(view.items[1].frame.minY == 84)
        #expect(view.header.frame.height == 52)
    }

    @Test func opensOnTheTabAskedForOrTheOneItWasLeftOn() throws {
        let (pages, _) = PageWindowsTests.make()
        pages.openSettings(tab: .files)
        let first = try #require(pages.settingsWindow)
        #expect(first.activeTab == .files)
        // Asking again shows the open one, switched to the tab asked for.
        pages.openSettings(tab: .shortcuts)
        #expect(pages.settingsWindow === first)
        #expect(first.activeTab == .shortcuts)
        pages.openSettings()
        #expect(first.activeTab == .shortcuts)
        first.settingsView.select(tab: .previews)
        #expect(pages.lastSettingsTab == .previews)
        first.close()
        #expect(pages.settingsWindow == nil)
        // It opens again where it was left, for this session.
        pages.openSettings()
        #expect(pages.settingsWindow?.activeTab == .previews)
        pages.settingsWindow?.close()
        // Help's Customize… opens Settings on Shortcuts.
        pages.openSettingsOnShortcuts()
        #expect(pages.settingsWindow?.activeTab == .shortcuts)
        pages.settingsWindow?.close()
    }

    @Test func showsOnlyTheSidebarAndANoticeWhenThePreferencesDontLoad() throws {
        let (controller, _) = Kit.make(loads: false)
        let view = controller.settingsView
        #expect(view.page == nil)
        #expect(texts("settings.section", in: view).count == 4)
        let notice = try #require(view.noticeText)
        #expect(notice.stringValue == "Couldn’t load the settings.")
        Kit.click(view.noticeButton)
        #expect(view.notice == nil)
    }

    @Test func drawsTheLineUnderTheTitleOnlyOnceThePageHasScrolled() throws {
        let (controller, _) = Kit.make(tab: .shortcuts)
        let view = controller.settingsView
        #expect(!view.headerShowsLine)
        view.scroll.contentView.scroll(to: NSPoint(x: 0, y: 40))
        #expect(view.headerShowsLine)
        view.select(tab: .general)
        #expect(!view.headerShowsLine)
    }

    // The page is at most 600 wide, 20 in from the sidebar and 4 under the header; groups are cards
    @Test func laysOutThePageAndItsGroups() throws {
        let (controller, _) = Kit.make()
        let page = try Kit.page(controller)
        // 800 - 196 = 604 for the pane; the scroll bar's 8, then 20 and 12 of padding: 564.
        #expect(page.frame == NSRect(x: 20, y: 4, width: 564, height: page.frame.height))
        let groups = views("settings.group", in: page).compactMap { $0 as? SettingsSectionView }
        #expect(groups.map { $0.titleText?.stringValue } == ["Appearance", "Behavior"])
        let behavior = try #require(groups.last)
        // A title row of 22, then the card; rows at least 40, 12 in from its sides.
        #expect(behavior.card.frame.minY == 22)
        let rows = behavior.card.rows.compactMap { $0 as? SettingsRowView }
        #expect(rows.count == 6)
        #expect(rows.allSatisfy { $0.frame.height >= 40 && $0.frame.minX == 12 })
        // No line under the last row of a group, whichever row that is.
        #expect(rows.map(\.drawsSeparator) == [true, true, true, true, true, false])
    }

    // MARK: General

    @Test func offersAutoLightAndDarkOneAccentAndNothingElseToStyle() throws {
        let (controller, recorder) = Kit.make()
        let view = controller.settingsView
        let options = views("settings.appearance", in: view).compactMap { $0 as? AppearanceOption }
        #expect(options.map(\.title) == ["Auto", "Light", "Dark"])
        #expect(options.map(\.isSelected) == [false, true, false])
        let titles = views("settings.row.title", in: view).compactMap { ($0 as? NSTextField)?.stringValue }
        #expect(
            titles == [
                "Theme", "Accent color", "Reopen the last folder and tabs", "Show notifications",
                "Mark copied and cut items", "Calculate folder sizes automatically",
                "Show available space in every folder", "Use more memory, disk and processor for speed",
            ])
        Kit.click(options[2])
        #expect(recorder.saved["theme"] == .string("dark"))
        #expect(options.map(\.isSelected) == [false, false, true])
        // The thumbnail is 56 by 36 in a ring of 2.
        #expect(options[0].frame.size.width == 60)
    }

    // The colour panel opened from the custom swatch closes when its page goes, by another section or the window
    // closing: colours picked in it would reach no swatch.
    @Test func theColorPanelClosesWithItsPageAndItsWindow() throws {
        defer { ColorPanelRelay.shared.picked = nil }
        let (controller, _) = Kit.make()
        // As the panel does, without putting it on screen.
        controller.openColorPicker = { _, picked in ColorPanelRelay.shared.picked = picked }
        func openCustom() throws {
            let swatches = views("settings.accent", in: controller.settingsView).compactMap { $0 as? AccentSwatch }
            let custom: AccentSwatch = try #require(swatches.last)
            Kit.click(custom)
            #expect(ColorPanelRelay.shared.picked != nil)
        }
        try openCustom()
        controller.show(tab: .previews)
        #expect(ColorPanelRelay.shared.picked == nil)
        controller.show(tab: .general)
        try openCustom()
        controller.close()
        #expect(ColorPanelRelay.shared.picked == nil)
    }

    @Test func offersTheAccentsAndACustomColorForAnyOther() throws {
        let preferences = AppPreferences.defaults(theme: .light).with { $0.accent = "#a550a7" }
        let (controller, recorder) = Kit.make(preferences: preferences)
        let swatches = views("settings.accent", in: controller.settingsView).compactMap { $0 as? AccentSwatch }
        #expect(
            swatches.map { $0.accessibilityLabel() ?? "" } == [
                "Accent color System, follows System Settings", "Accent color Blue", "Accent color Purple",
                "Accent color Pink", "Accent color Red", "Accent color Orange", "Accent color Yellow",
                "Accent color Green", "Accent color Graphite", "Accent color Copper", "Accent color Custom",
            ])
        #expect(swatches.filter(\.isSelected).map(\.toolTip) == ["Purple"])
        #expect(swatches.first?.toolTip == "System: follows System Settings")
        #expect(swatches.last?.toolTip == "Custom Color")
        // 15 across, 7 apart: eleven of them.
        #expect(swatches[1].frame.minX - swatches[0].frame.minX == 22)
        let selector = try #require(swatches.first?.superview as? AccentSelector)
        #expect(selector.preferredSize == NSSize(width: 11 * 15 + 10 * 7, height: 15))
        #expect(swatches.last?.frame.maxX == 235)
        Kit.click(swatches[7])
        #expect(recorder.saved["accent"] == .string("#62ba46"))

        // A color that is no preset: the custom swatch is pressed and shows it.
        recorder.pickedColor = "#123ABC"
        Kit.click(swatches.last)
        #expect(recorder.saved["accent"] == .string("#123abc"))
        #expect(swatches.last?.isSelected == true)
        #expect(swatches.last?.customFill == RGBA(hex: "#123abc"))
        // A value that is not #rrggbb is ignored.
        recorder.pickedColor = "red"
        Kit.click(swatches.last)
        #expect(recorder.saved["accent"] == .string("#123abc"))
        // The picker opened on the accent each time.
        #expect(recorder.colorPickerStarts == ["#62ba46", "#123abc"])
    }

    // System comes first and is the accent of a new install: it shows the accent of System Settings with a mark of its
    // own, and the custom color opens on that accent
    @Test func offersTheSystemAccentFirstAndOpensTheCustomColorOnIt() throws {
        let model = AppearanceModel(
            theme: .light, accent: "system", systemPrefersDark: { false }, systemAccent: { "#f7821b" },
            setNativeAppearance: { _ in })
        let (controller, recorder) = Kit.make(model: model)
        let swatches = views("settings.accent", in: controller.settingsView).compactMap { $0 as? AccentSwatch }
        let system = try #require(swatches.first)
        #expect(system.isSystem)
        #expect(system.color == nil)
        #expect(system.systemAccent() == "#f7821b")
        #expect(swatches.filter(\.isSelected) == [system])
        #expect(swatches.last?.customFill == nil)

        // Drawn in the accent of System Settings, with a mark at its center in the color that reads on it.
        func drawn(_ swatch: AccentSwatch) throws -> (CGFloat, CGFloat) -> RGBA? {
            let image = try #require(swatch.bitmapImageRepForCachingDisplay(in: swatch.bounds))
            swatch.cacheDisplay(in: swatch.bounds, to: image)
            let scale = CGFloat(image.pixelsWide) / swatch.bounds.width
            return { x, y in
                image.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB).map {
                    RGBA(red: Double($0.redComponent), green: Double($0.greenComponent), blue: Double($0.blueComponent))
                }
            }
        }
        // The cached bitmap goes through the screen's color profile: near, not exact.
        func near(_ a: RGBA?, _ b: RGBA?) -> Bool {
            guard let a, let b else { return false }
            return abs(a.red - b.red) < 0.03 && abs(a.green - b.green) < 0.03 && abs(a.blue - b.blue) < 0.03
        }
        let pixel = try drawn(system)
        // Off the mark it is the color the Orange swatch is drawn in.
        let orange = try #require(swatches.first { $0.value == "#f7821b" })
        let edge = pixel(7.5, 2.5)
        let preset = try drawn(orange)(7.5, 2.5)
        #expect(near(edge, preset), "\(edge?.hexString ?? "none") \(preset?.hexString ?? "none")")
        let mark = AccentPalette(hex: "#f7821b", appearance: .light).onSolid
        let inner = stride(from: 4.0, through: 11, by: 0.5).flatMap { x in
            stride(from: 4.0, through: 11, by: 0.5).compactMap { y in pixel(x, y) }
        }
        #expect(inner.contains { near($0, mark) }, "\(Set(inner.map(\.hexString)).sorted())")

        recorder.pickedColor = nil
        Kit.click(swatches.last)
        #expect(recorder.colorPickerStarts == ["#f7821b"])
        Kit.click(swatches[1])
        #expect(recorder.saved["accent"] == .string("#007aff"))
        #expect(system.isSelected == false)
        Kit.click(system)
        #expect(recorder.saved["accent"] == .string("system"))
        #expect(system.isSelected)
    }

    // Restore Defaults puts back the theme and the accent only
    @Test func restoresTheDefaultAppearanceWithThePushButton() throws {
        let preferences = AppPreferences.defaults(theme: .dark).with {
            $0.accent = "#e0383e"
            $0.markClipboardItems = false
        }
        let (controller, recorder) = Kit.make(preferences: preferences)
        let restore = try #require(
            Kit.button("Restore the default appearance", in: controller.settingsView) as? SystemButton)
        #expect(restore.title == "Restore Default Appearance")
        Kit.click(restore)
        #expect(recorder.patches == [["theme": .string("auto"), "accent": .string("system")]])
    }

    @Test func changesTheBehaviorWithOneSwitchEach() throws {
        let (controller, recorder) = Kit.make()
        let switches = views("settings.switch", in: controller.settingsView).compactMap { $0 as? SettingsSwitch }
        #expect(
            switches.map { $0.accessibilityLabel() ?? "" } == [
                "Reopen the last folder and tabs", "Show notifications", "Mark copied and cut items",
                "Calculate folder sizes automatically", "Show available space in every folder",
            ])
        // On at first but the room left on the disk in every folder, which Finder too shows only when asked.
        #expect(switches.map(\.isOn) == [true, true, true, true, false])
        #expect(switches.allSatisfy { $0.frame.size == SettingsMetrics.switchSize })
        for control in switches { Kit.click(control) }
        #expect(
            recorder.saved == [
                "restoreSessionOnStartup": .bool(false), "notificationsEnabled": .bool(false),
                "markClipboardItems": .bool(false), "autoCalculateFolderSizes": .bool(false),
                "showAvailableSpace": .bool(true),
            ])
        // No duration to set for notifications.
        let notifications = try Kit.row("Show notifications", in: controller)
        #expect(
            notifications.descriptionText?.stringValue
                == "Short messages in the window, such as when a copy, a move or the Trash finishes.")
    }

    // MARK: Saving

    @Test func savesEditsAndShowsTheOnesMadeElsewhere() throws {
        let (controller, recorder) = Kit.make()
        // Loading is not written back.
        #expect(recorder.patches.isEmpty)
        let switches = views("settings.switch", in: controller.settingsView).compactMap { $0 as? SettingsSwitch }
        // Each edit changes the app's preferences, with only what it changed.
        Kit.click(switches[1])
        Kit.click(switches[2])
        #expect(recorder.patches == [["notificationsEnabled": .bool(false)], ["markClipboardItems": .bool(false)]])
        // Another window's change is shown and not written back.
        recorder.current.autoCalculateFolderSizes = false
        controller.preferencesChanged(PreferencesChange(keys: [.autoCalculateFolderSizes], senderID: 3))
        #expect(!switches[3].isOn)
        #expect(recorder.patches.count == 2)
        // The window's own change, told back to it, changes nothing.
        controller.preferencesChanged(PreferencesChange(keys: [.markClipboardItems], senderID: nil))
        #expect(!switches[2].isOn)
        #expect(recorder.patches.count == 2)
    }

    // MARK: Previews

    // Every kind shows its previews at first; a switch turns its kind off or on, the kinds kept in their own order,
    // and Restore Defaults turns every kind on again.
    @Test func eachKindsPreviewsHaveASwitch() throws {
        let (controller, recorder) = Kit.make(tab: .previews)
        let switches = PreviewKind.allCases.compactMap {
            try? Kit.control($0.label, SettingsSwitch.self, in: controller)
        }
        // What the switches do is said first, under the title, above them.
        Kit.layout(controller)
        let note = try #require(views("settings.sectionNote", in: controller.settingsView).first)
        let section = try #require(note.superview as? SettingsSectionView)
        #expect(note.frame.maxY <= section.card.frame.minY)
        #expect(section.titleText.map { $0.frame.maxY <= note.frame.minY } == true)
        let allOn = { switches.allSatisfy { $0.isOn } }
        #expect(switches.count == PreviewKind.allCases.count)
        #expect(allOn())
        Kit.click(try Kit.control("Source code", SettingsSwitch.self, in: controller))
        Kit.click(try Kit.control("Text", SettingsSwitch.self, in: controller))
        #expect(recorder.saved["iconPreviewKindsOff"] == .array([.string("text"), .string("sourceCode")]))
        Kit.click(try Kit.control("Text", SettingsSwitch.self, in: controller))
        #expect(recorder.saved["iconPreviewKindsOff"] == .array([.string("sourceCode")]))
        let restore = try #require(
            Kit.button("Show the previews of every kind", in: controller.settingsView) as? SystemButton)
        Kit.click(restore)
        #expect(recorder.saved["iconPreviewKindsOff"] == .array([]))
        #expect(allOn())
    }

    // The format on the pictures of Preview Grid and Preview Rows is off at first, as a caption's name says it already;
    // its switch turns it on and off again.
    @Test func theFormatOnPicturesIsASwitchOffAtFirst() throws {
        let (controller, recorder) = Kit.make(tab: .previews)
        let control = try Kit.control("Show the format on pictures", SettingsSwitch.self, in: controller)
        #expect(!control.isOn)
        Kit.click(control)
        #expect(recorder.saved["previewFormatBadges"] == .bool(true))
        Kit.click(control)
        #expect(recorder.saved["previewFormatBadges"] == .bool(false))
    }

    // The format on pictures has its group first on the page, above the icon previews' kinds, 20 apart as every group.
    @Test func theFormatOnPicturesComesAboveTheIconPreviews() throws {
        let (controller, _) = Kit.make(tab: .previews)
        Kit.layout(controller)
        let page = try Kit.page(controller)
        let sections = page.blocks.compactMap { $0 as? SettingsSectionView }
        #expect(sections.map { $0.titleText?.stringValue } == ["Preview Grid and Preview Rows", "Icon previews"])
        #expect(sections[0].frame.minY == 0)
        #expect(sections[1].frame.minY == sections[0].frame.maxY + SettingsMetrics.sectionGap)
        let format = try Kit.control("Show the format on pictures", SettingsSwitch.self, in: controller)
        let first = try Kit.control(PreviewKind.allCases[0].label, SettingsSwitch.self, in: controller)
        #expect(format.isDescendant(of: sections[0]))
        #expect(first.isDescendant(of: sections[1]))
    }

    // With no row selected (the selection cleared), ⌫, Return and Space act on no row; an arrow selects the first.
    @Test func keysActOnNoRowWhileNoneIsSelected() async throws {
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.openWithApplications = [
                OpenWithApplication(id: "a", appPath: "/Applications/Zed.app", appName: "Zed"),
                OpenWithApplication(id: "b", appPath: "/Applications/Nova.app", appName: "Nova"),
            ]
        }
        let (controller, recorder) = Kit.make(tab: .files, preferences: preferences)
        let apps = try Kit.list("First in Open With", in: controller)
        let start = Kit.names(apps)
        controller.window?.makeFirstResponder(apps.table)
        apps.table.deselectAll(nil)
        #expect(apps.selectedIndex == nil)
        recorder.pickedApplication = ApplicationSelection(appPath: "/Applications/Other.app", appName: "Other")
        apps.table.keyDown(with: Kit.key(Kit.backspace.0, code: Kit.backspace.1, window: controller.window))
        apps.table.keyDown(with: Kit.key(Kit.returnKey.0, code: Kit.returnKey.1, window: controller.window))
        await Kit.settle()
        #expect(Kit.names(apps) == start)
        #expect(recorder.saved["openWithApplications"] == nil)
        apps.table.keyDown(with: Kit.key(Kit.down.0, code: Kit.down.1, window: controller.window))
        #expect(apps.selectedIndex == 0)
    }

    // A picker that fails says so; a cancelled one changes nothing
    @Test func saysWhenAPickerCouldNotBeShown() async throws {
        let (controller, recorder) = Kit.make(tab: .files)
        recorder.pickerFails = true
        Kit.click(Kit.barButton("Add app to Open With", in: controller.settingsView))
        await Kit.settle()
        #expect(controller.settingsView.noticeText?.stringValue == "Couldn’t choose an app.")
    }

    // MARK: Search results' columns

    // No section has columns (the List's header chooses them) nor a row that sets the options searches start with,
    // which are the ones last chosen in a search field. There is no Browsing section: where favorites show is among the
    // folder tree's options.
    @Test func noSectionHasColumnsNorSearchOptions() throws {
        #expect(SettingsTab.allCases == [.general, .previews, .files, .shortcuts])
        for tab in SettingsTab.allCases {
            let (controller, recorder) = Kit.make(tab: tab)
            let titles = views("settings.row.title", in: controller.settingsView).compactMap {
                ($0 as? NSTextField)?.stringValue
            }
            for gone in ["Search in", "Match as", "Search subfolders", "Typing filters by", "Show favorites", "Sizes"] {
                #expect(!titles.contains(gone), "\(tab) \(gone)")
            }
            // The columns are chosen on the List's header, not here.
            #expect(!Kit.lists(in: controller).contains { $0.label.hasPrefix("Columns") })
            #expect(recorder.saved.isEmpty)
        }
    }

    // MARK: Files

    @Test func rendersAndUpdatesFileOpeningPreferences() throws {
        let (controller, recorder) = Kit.make(tab: .files)
        let titles = views("settings.row.title", in: controller.settingsView).compactMap {
            ($0 as? NSTextField)?.stringValue
        }
        #expect(
            titles == [
                "Double-click a file", "Return", "Open disk images and archives in", "Open or edit at most",
                "Text editor", "Terminal",
            ])
        // Opening Files is a grid: a column for the file views and one for Previews, a row for a double-click and
        // one for Return, and what always opens under it.
        let grid = try #require(
            views("settings.openingGrid", in: controller.settingsView).first as? SettingsOpeningGrid)
        #expect(grid.note.stringValue == "Apps, folders, installers, disk images and scripts always open.")
        #expect(grid.doubleClick[.files]?.value == "open" && grid.doubleClick[.previews]?.value == "viewer")
        #expect(grid.returnKey[.files]?.value == "rename" && grid.returnKey[.previews]?.value == "rename")
        #expect(grid.doubleClick[.files]?.itemTitles == ["Open with its app", "Show in Viewer"])
        #expect(grid.returnKey[.previews]?.itemTitles == ["Rename", "Show in Viewer"])
        grid.doubleClick[.files]?.choose("viewer")
        grid.returnKey[.previews]?.choose("viewer")
        #expect(grid.doubleClick[.files]?.frame.minX == grid.returnKey[.files]?.frame.minX)
        #expect((grid.doubleClick[.files]?.frame.maxX ?? 0) < (grid.doubleClick[.previews]?.frame.minX ?? 0))
        try Kit.control("Open disk images and archives in", SettingsPopup.self, in: controller).choose("tab")
        let limit = try Kit.control("Open or edit at most", SettingsNumberField.self, in: controller)
        #expect(limit.field.stringValue == "5")
        // Not whole digits: the default; else brought into 1 to 50.
        limit.field.stringValue = "80"
        limit.commit()
        #expect(limit.field.stringValue == "50")
        limit.field.stringValue = "2.5"
        limit.commit()
        #expect(limit.field.stringValue == "5")
        limit.field.stringValue = " 12 "
        limit.commit()
        #expect(
            recorder.saved == [
                "doubleClickAction": .string("viewer"), "previewsReturnKeyAction": .string("viewer"),
                "diskImageOpensIn": .string("tab"),
                "openItemLimit": .number(12),
            ])
    }

    // Typed and left, the limit is committed whatever its number formatter makes of the text.
    @Test func theItemLimitIsCommittedWhenTheFieldIsLeft() throws {
        let (controller, recorder) = Kit.make(tab: .files)
        let window = try #require(controller.window)
        let limit = try Kit.control("Open or edit at most", SettingsNumberField.self, in: controller)
        for (typed, shown) in [("2.5", "5"), ("80", "50"), ("7", "7")] {
            #expect(window.makeFirstResponder(limit.field))
            let editor = try #require(window.firstResponder as? NSTextView)
            editor.string = typed
            #expect(window.makeFirstResponder(nil))
            #expect(limit.field.stringValue == shown)
        }
        #expect(recorder.patches.compactMap { $0["openItemLimit"] } == [.number(50), .number(7)])
    }

    @Test func choosesTheTerminalAppFromItsPopUpOrGoesBackToTheDefault() async throws {
        let (controller, recorder) = Kit.make(tab: .files)
        let terminal = try Kit.control("Terminal", SettingsAppPopup.self, in: controller)
        #expect(terminal.application.appName == "Terminal")
        #expect(terminal.itemTitles == ["Terminal", "", "Choose…"])
        #expect(terminal.titleOfSelectedItem == "Terminal")
        #expect(terminal.itemArray[1].isSeparatorItem)
        recorder.pickedApplication = ApplicationSelection(appPath: "/Applications/iTerm.app", appName: "iTerm")
        terminal.choose(at: 2)
        // The button goes on showing the app in use while the picker is open.
        #expect(terminal.titleOfSelectedItem == "Terminal")
        await Kit.settle()
        #expect(terminal.application.appName == "iTerm")
        #expect(recorder.saved["terminalApp"]?["appName"] == .string("iTerm"))
        #expect(terminal.itemTitles == ["iTerm", "Terminal", "", "Choose…"])
        #expect(terminal.titleOfSelectedItem == "iTerm")
        // Choosing the app in use changes nothing; choosing the default clears the custom app.
        let patches = recorder.patches.count
        terminal.choose(at: 0)
        #expect(recorder.patches.count == patches)
        terminal.choose(at: 1)
        #expect(recorder.saved["terminalApp"] == .null)
        #expect(terminal.application.appName == "Terminal")
        #expect(terminal.itemTitles == ["Terminal", "", "Choose…"])
        // A cancelled picker changes nothing.
        recorder.pickedApplication = nil
        let editor = try Kit.control("Text editor", SettingsAppPopup.self, in: controller)
        editor.choose(at: 2)
        await Kit.settle()
        #expect(editor.application.appName == "TextEdit")
        #expect(editor.titleOfSelectedItem == "TextEdit")
    }

    @Test func editsTheAppsAlwaysInOpenWithByTheirIDs() async throws {
        let apps = [
            OpenWithApplication(id: "a", appPath: "/Applications/Zed.app", appName: "Zed"),
            OpenWithApplication(id: "b", appPath: "/Applications/Gone.app", appName: "Gone"),
        ]
        let preferences = AppPreferences.defaults(theme: .light).with { $0.openWithApplications = apps }
        let recorderMissing: Set<String> = ["/Applications/Gone.app"]
        let (controller, recorder) = Kit.make(tab: .files, preferences: preferences)
        recorder.missing = recorderMissing
        controller.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
        await Kit.settle()
        Kit.layout(controller)
        let list = try Kit.list("First in Open With", in: controller)
        #expect(Kit.names(list) == ["Zed", "Gone"])
        #expect(list.rows.map(\.spec.missing) == [false, true])
        #expect(list.rows[1].pathText.stringValue == "Not found · /Applications/Gone.app")
        list.select(1)
        list.move(1, to: 0)
        #expect(recorder.saved["openWithApplications"]?.array?.map { $0["id"] } == [.string("b"), .string("a")])
        recorder.pickedApplication = ApplicationSelection(appPath: "/Applications/Nova.app", appName: "Nova")
        Kit.click(Kit.barButton("Change Gone", in: controller.settingsView))
        await Kit.settle()
        #expect(Kit.names(list) == ["Nova", "Zed"])
        Kit.click(Kit.barButton("Add app to Open With", in: controller.settingsView))
        await Kit.settle()
        #expect(Kit.names(list) == ["Nova", "Zed", "Nova"])
        let ids = recorder.saved["openWithApplications"]?.array?.compactMap { $0["id"]?.string } ?? []
        #expect(ids.count == 3 && Set(ids).count == 3 && ids[2].hasPrefix("open-with-"))
        list.select(0)
        Kit.click(Kit.barButton("Remove Nova", in: controller.settingsView))
        #expect(Kit.names(list) == ["Zed", "Nova"])
    }

    @Test func rowsCountTheirLine() throws {
        let (controller, _) = Kit.make(tab: .files)
        let rows = views("settings.row", in: controller.settingsView).compactMap { $0 as? SettingsRowView }
        let editor = try #require(rows.first { $0.titleText.stringValue == "Text editor" })
        #expect(editor.frame.height == 41)
        #expect(editor.control.frame.minY == 8)
        #expect(editor.titleText.frame.minY == 12.5)
        let terminal = try #require(rows.first { $0.titleText.stringValue == "Terminal" })
        #expect(terminal.frame.height == 40)
    }

    // A list row's name starts its gap after the control before it.
    @Test func aListRowsNameStartsAfterItsLeadingControl() throws {
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.openWithApplications = [OpenWithApplication(id: "a", appPath: "/Applications/Zed.app", appName: "Zed")]
        }
        let (controller, _) = Kit.make(tab: .files, preferences: preferences)
        let apps = try Kit.list("First in Open With", in: controller)
        let names = views("settings.list.name", in: apps).compactMap { $0 as? FlushTextField }
        let name = try #require(names.first)
        let row = try #require(name.superview as? SettingsListRow)
        let leading = try #require(row.spec.leading)
        #expect(name.frame.minX == leading.frame.maxX + SettingsMetrics.listRowGap)
    }

    // The Files tab, row by row, with its app menu.
    @Test func laysTheFilesTabOutWithItsAppMenuFoundRowByRow() throws {
        let (controller, _) = Kit.make(tab: .files)
        // The number sits right-aligned in a field 48 wide that reads whole numbers.
        let limit = try Kit.control("Open or edit at most", SettingsNumberField.self, in: controller)
        limit.layoutSubtreeIfNeeded()
        #expect(limit.field.alignment == .right)
        #expect(limit.field.frame.minX == 0 && limit.field.frame.width == 48)
        #expect((limit.field.formatter as? NumberFormatter)?.allowsFloats == false)
        // An empty First in Open With is its bar at the top of a row that keeps the 40 every row has; the note
        // comes 6 under that.
        let groups = views("settings.group", in: controller.settingsView).compactMap { $0 as? SettingsSectionView }
        let openWith = try #require(groups.first { $0.titleText?.stringValue == "First in Open With" })
        let list = try Kit.list("First in Open With", in: controller)
        #expect(list.rows.isEmpty)
        #expect(list.frame == NSRect(x: 0, y: 0, width: openWith.card.frame.width, height: 28))
        #expect(openWith.card.frame.height == 40)
        // The bar's controls, + and − as one segmented control, are centred under its top line.
        #expect(list.bar.subviews.count == 2 && list.bar.subviews.first is NSSegmentedControl)
        #expect(list.bar.subviews.allSatisfy { abs($0.frame.midY - 14.5) <= 0.5 })
        // The app menu's items, the chosen one first, with the app's icon.
        let editor = try Kit.control("Text editor", SettingsAppPopup.self, in: controller)
        #expect(editor.itemTitles == ["TextEdit", "", "Choose…"])
        #expect(editor.titleOfSelectedItem == "TextEdit")
        #expect(editor.itemArray[0].image != nil && editor.itemArray[2].image == nil)
    }
}

extension AppPreferences {
    /// These preferences with a change.
    func with(_ change: (inout AppPreferences) -> Void) -> AppPreferences {
        var copy = self
        change(&copy)
        return copy
    }
}
