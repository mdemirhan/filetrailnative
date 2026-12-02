import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct SettingsWindowTests {
    typealias Kit = SettingsTestKit

    // MARK: The window

    @Test func isAWindowOf720By540ThatIsOpaqueAndNotFullScreenable() throws {
        let (controller, _) = Kit.make()
        let window = try #require(controller.window)
        #expect(window.title == "Settings")
        #expect(window.contentRect(forFrameRect: window.frame).size == NSSize(width: 720, height: 540))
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
        #expect(view.sectionTitles == ["General", "Browsing", "Previews", "Files", "Shortcuts"])
        #expect(texts("settings.title", in: view) == ["General"])
        #expect(views("settings.shortcuts.search", in: view).isEmpty)
        var told: [SettingsTab] = []
        controller.onTabChange = { told.append($0) }
        Kit.click(view.items[4])
        Kit.layout(controller)
        #expect(texts("settings.title", in: view) == ["Shortcuts"])
        #expect(told == [.shortcuts])
        let field = try #require(views("settings.shortcuts.search", in: view).first)
        #expect(field.isDescendant(of: view.header))
        #expect(field.frame.width == 200)
        #expect(view.items.map(\.isCurrent) == [false, false, false, false, true])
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
        first.settingsView.select(tab: .browsing)
        #expect(pages.lastSettingsTab == .browsing)
        first.close()
        #expect(pages.settingsWindow == nil)
        // It opens again where it was left, for this session.
        pages.openSettings()
        #expect(pages.settingsWindow?.activeTab == .browsing)
        pages.settingsWindow?.close()
        // Help's Customize… opens Settings on Shortcuts.
        pages.openSettingsOnShortcuts()
        #expect(pages.settingsWindow?.activeTab == .shortcuts)
        pages.settingsWindow?.close()
    }

    @Test func escapeClosesAnOpenPopUpBeforeTheWindow() throws {
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: "/Users/demo")
        }
        let (controller, _) = Kit.make(tab: .browsing, preferences: preferences)
        let window = try #require(controller.window as? PageWindow)
        #expect(window.closesOnEscape)
        let button = try #require(
            views("settings.favoriteIcon", in: controller.settingsView).first as? FavoriteIconButton)
        Kit.click(button)
        #expect(controller.popovers.isOpen)
        let escape = Kit.key(Kit.escape.0, code: Kit.escape.1, window: window)
        // The grid takes Escape: only it closes, and its button has the keyboard again.
        #expect(controller.handle(escape))
        #expect(!controller.popovers.isOpen)
        #expect(window.firstResponder === button)
        // A second Escape goes on to the window, which closes.
        #expect(!controller.handle(escape))
    }

    @Test func showsOnlyTheSidebarAndANoticeWhenThePreferencesDontLoad() throws {
        let (controller, _) = Kit.make(loads: false)
        let view = controller.settingsView
        #expect(view.page == nil)
        #expect(texts("settings.section", in: view).count == 5)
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

    // The page is at most 560 wide, 20 in from the sidebar and 4 under the header; groups are cards
    @Test func laysOutThePageAndItsGroups() throws {
        let (controller, _) = Kit.make()
        let page = try Kit.page(controller)
        // 720 - 196 = 524 for the pane; the scroll bar's 8, then 20 and 12 of padding: 484.
        #expect(page.frame == NSRect(x: 20, y: 4, width: 484, height: page.frame.height))
        let groups = views("settings.group", in: page).compactMap { $0 as? SettingsSectionView }
        #expect(groups.map { $0.titleText?.stringValue } == ["Appearance", "Behavior"])
        let behavior = try #require(groups.last)
        // A title row of 22, then the card; rows at least 40, 12 in from its sides.
        #expect(behavior.card.frame.minY == 22)
        let rows = behavior.card.rows.compactMap { $0 as? SettingsRowView }
        #expect(rows.count == 5)
        #expect(rows.allSatisfy { $0.frame.height >= 40 && $0.frame.minX == 12 })
        // No line under the last row of a group, whichever row that is.
        #expect(rows.map(\.drawsSeparator) == [true, true, true, true, false])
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
                "Use more memory, disk and processor for speed",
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
        controller.show(tab: .browsing)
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
                "Calculate folder sizes automatically",
            ])
        #expect(switches.allSatisfy { $0.isOn })
        #expect(switches.allSatisfy { $0.frame.size == SettingsMetrics.switchSize })
        for control in switches { Kit.click(control) }
        #expect(
            recorder.saved == [
                "restoreSessionOnStartup": .bool(false), "notificationsEnabled": .bool(false),
                "markClipboardItems": .bool(false), "autoCalculateFolderSizes": .bool(false),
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

    // MARK: Browsing

    @Test func setsEveryViewsSizesAtOnce() throws {
        let (controller, recorder) = Kit.make(tab: .browsing, preferences: .defaults(theme: .light))
        let density = try Kit.control("Sizes", SettingsPopup.self, in: controller)
        #expect(density.title == "Default")
        #expect(density.options.map(\.title) == ["Default", "Match Finder"])
        density.choose("finder")
        #expect(recorder.saved == ["density": .string("finder")])
        #expect(density.title == "Match Finder")
        // Expand Folders with a Single Click is the folder tree's own, in its options bar and View ▸ Folder Tree.
        let rows = views("settings.row", in: controller.settingsView).compactMap { $0 as? SettingsRowView }
        #expect(!rows.contains { $0.titleText.stringValue == "Expand folders with a single click" })
        // A pop-up is as wide as its longest choice, and at least 120.
        #expect(density.frame.width >= 120)
        #expect(density.frame.height == 24)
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

    @Test func listsFavoritesInTheFolderTreeFirst() throws {
        let (controller, recorder) = Kit.make(tab: .browsing)
        let placement = try Kit.control("Show favorites", SettingsPopup.self, in: controller)
        #expect(placement.options.map(\.title) == ["In the folder tree", "In their own section"])
        #expect(placement.title == "In the folder tree")
        placement.choose("separate")
        #expect(recorder.saved == ["favoritesPlacement": .string("separate")])
    }

    // "Change…" replaces the favorite it was chosen for, though another window changed the list while the picker was
    // open.
    @Test func changeReplacesTheFavoriteItWasChosenForThoughTheListChangedMeanwhile() async throws {
        let home = "/Users/demo"
        let favorites = Favorites.defaults(homePath: home)
        let preferences = AppPreferences.defaults(theme: .light).with { $0.favorites = favorites }
        let (controller, recorder) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let list = try Kit.list("Favorites", in: controller)
        #expect(Kit.names(list) == ["Applications", "Desktop", "Documents", "Downloads"])
        controller.window?.makeFirstResponder(list.table)
        list.keyDown(with: Kit.key(Kit.down.0, code: Kit.down.1, window: controller.window))
        #expect(list.selectedIndex == 1)
        recorder.pickedDirectory = "\(home)/Projects"
        list.keyDown(with: Kit.key(Kit.returnKey.0, code: Kit.returnKey.1, window: controller.window))
        // While the picker is open, another window removes Applications: Desktop moves to the top.
        recorder.current.favorites = Array(favorites.dropFirst())
        controller.preferencesChanged(PreferencesChange(keys: [.favorites], senderID: 3))
        await Kit.settle()
        #expect(recorder.directoryRequests.last == "\(home)/Desktop")
        #expect(list.rows.map(\.spec.path) == ["\(home)/Projects", "\(home)/Documents", "\(home)/Downloads"])
    }

    @Test func editsTheFavoritesWithTheListItsBarAndTheIconGrid() async throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: home)
        }
        let (controller, recorder) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let list = try Kit.list("Favorites", in: controller)
        let start = Kit.names(list)
        #expect(start == ["Applications", "Desktop", "Documents", "Downloads"])
        #expect(list.rows[1].spec.path == "\(home)/Desktop")
        let icons = views("settings.favoriteIcon", in: controller.settingsView).compactMap { $0 as? FavoriteIconButton }
        #expect(icons.count == start.count)
        #expect(icons.first?.accessibilityLabel() == "Favorite icon for Applications")

        // The icon grid: 6 columns of 30, 4 apart, 6 of padding, the icon chosen filled; a choice applies and closes.
        Kit.click(icons[1])
        let grid = try #require(controller.popovers.view as? FavoriteIconGrid)
        #expect(grid.cells.count == FavoriteIconID.allCases.count)
        // The icons not chosen keep the neutral color.
        #expect(grid.frame.size == NSSize(width: 212, height: 144))
        #expect(grid.cells[0].frame.origin == NSPoint(x: 6, y: 6))
        #expect(grid.cells[1].frame.minX - grid.cells[0].frame.minX == 34)
        #expect(grid.cells.filter { !$0.isSelected }.allSatisfy { $0.iconColor == $0.theme.palette.iconNeutral })
        #expect(grid.cells.filter(\.isSelected).map(\.icon) == [icons[1].icon])
        let star = try #require(grid.cells.first { $0.icon == .star })
        #expect(star.accessibilityLabel() == "Favorite icon for \(start[1]): Star")
        Kit.click(star)
        #expect(!controller.popovers.isOpen)
        let saved = try #require(recorder.saved["favorites"]?.array)
        #expect(saved[1]["icon"] == .string("star"))
        // The click on the icon selected no row.
        #expect(list.selectedIndex == nil)

        // The list takes the keyboard on its first row; ↓ selects the next, ⌥↓ moves the row and keeps it selected,
        // Return changes it, ⌫ removes it.
        controller.window?.makeFirstResponder(list.table)
        #expect(list.selectedIndex == 0)
        list.keyDown(with: Kit.key(Kit.down.0, code: Kit.down.1, window: controller.window))
        #expect(list.selectedIndex == 1)
        list.keyDown(with: Kit.key(Kit.up.0, code: Kit.up.1, window: controller.window))
        list.keyDown(with: Kit.key(Kit.down.0, code: Kit.down.1, modifiers: .option, window: controller.window))
        #expect(list.selectedIndex == 1)
        #expect(Kit.names(list).prefix(2) == [start[1], start[0]])
        recorder.pickedDirectory = "/Users/demo/Projects"
        list.keyDown(with: Kit.key(Kit.returnKey.0, code: Kit.returnKey.1, window: controller.window))
        await Kit.settle()
        #expect(recorder.directoryRequests.last == "/Applications")
        #expect(list.rows[1].spec.path == "/Users/demo/Projects")
        list.keyDown(with: Kit.key(Kit.backspace.0, code: Kit.backspace.1, window: controller.window))
        #expect(!Kit.names(list).contains("Projects"))
        #expect(list.selectedIndex == 1)

        // + adds a folder once; a cancelled picker adds nothing.
        recorder.pickedDirectory = "/Users/demo/Music"
        let count = list.rows.count
        Kit.click(Kit.barButton("Add Favorite", in: controller.settingsView))
        await Kit.settle()
        #expect(list.rows.count == count + 1)
        Kit.click(Kit.barButton("Add Favorite", in: controller.settingsView))
        await Kit.settle()
        #expect(list.rows.count == count + 1)
        recorder.pickedDirectory = nil
        Kit.click(Kit.barButton("Add Favorite", in: controller.settingsView))
        await Kit.settle()
        #expect(list.rows.count == count + 1)
        #expect(recorder.directoryRequests.last == home)
        // The new favorite's icon is inferred from its path.
        #expect(recorder.saved["favorites"]?.array?.last?["icon"] == .string("music"))
        // Restore Defaults puts back the home folder's favorites.
        Kit.click(Kit.barButton("Restore the default favorites", in: controller.settingsView))
        #expect(Kit.names(list) == start)
    }

    // With no row selected (the selection cleared), ⌫, Return and Space act on no row; an arrow selects the first.
    @Test func keysActOnNoRowWhileNoneIsSelected() async throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: home)
        }
        let (controller, recorder) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let favorites = try Kit.list("Favorites", in: controller)
        let start = Kit.names(favorites)
        controller.window?.makeFirstResponder(favorites.table)
        favorites.table.deselectAll(nil)
        #expect(favorites.selectedIndex == nil)
        recorder.pickedDirectory = "\(home)/Projects"
        favorites.table.keyDown(with: Kit.key(Kit.backspace.0, code: Kit.backspace.1, window: controller.window))
        favorites.table.keyDown(with: Kit.key(Kit.returnKey.0, code: Kit.returnKey.1, window: controller.window))
        await Kit.settle()
        #expect(Kit.names(favorites) == start)
        #expect(recorder.directoryRequests.isEmpty)
        favorites.table.keyDown(with: Kit.key(Kit.down.0, code: Kit.down.1, window: controller.window))
        #expect(favorites.selectedIndex == 0)
    }

    // A folder that is a favorite already, chosen for Add or Change…: nothing changes, and a notice says so.
    @Test func saysWhenTheFolderChosenIsAFavoriteAlready() async throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: home)
        }
        let (controller, recorder) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let list = try Kit.list("Favorites", in: controller)
        let start = list.rows.map(\.spec.path)
        recorder.pickedDirectory = "\(home)/Desktop"
        Kit.click(Kit.barButton("Add Favorite", in: controller.settingsView))
        await Kit.settle()
        #expect(list.rows.map(\.spec.path) == start)
        #expect(controller.settingsView.noticeText?.stringValue == "\u{201C}Desktop\u{201D} is already a favorite.")
        controller.settingsView.dismissNotice()

        list.select(0)
        recorder.pickedDirectory = "\(home)/Documents"
        Kit.click(Kit.barButton("Change Applications", in: controller.settingsView))
        await Kit.settle()
        #expect(list.rows.map(\.spec.path) == start)
        #expect(controller.settingsView.noticeText?.stringValue == "\u{201C}Documents\u{201D} is already a favorite.")
        #expect(recorder.saved["favorites"] == nil)
    }

    @Test func letsATrashFavoriteBeRemoved() throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = [FavoritePreference(path: "\(home)/.Trash", icon: .trash)]
        }
        let (controller, recorder) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let list = try Kit.list("Favorites", in: controller)
        #expect(Kit.names(list) == ["Trash"])
        list.select(0)
        let remove = try #require(Kit.barButton("Remove Trash", in: controller.settingsView))
        #expect(remove.isEnabled)
        Kit.click(remove)
        #expect(recorder.saved["favorites"] == .array([]))
        #expect(
            Kit.barButton("Remove", in: controller.settingsView)?.isEnabled == false)
    }

    // A picker that fails says so; a cancelled one changes nothing
    @Test func saysWhenAPickerCouldNotBeShown() async throws {
        let (controller, recorder) = Kit.make(tab: .browsing)
        recorder.pickerFails = true
        Kit.click(Kit.barButton("Add Favorite", in: controller.settingsView))
        await Kit.settle()
        #expect(controller.settingsView.noticeText?.stringValue == "Couldn’t choose a folder.")
        controller.settingsView.select(tab: .files)
        Kit.click(Kit.barButton("Add app to Open With", in: controller.settingsView))
        await Kit.settle()
        #expect(controller.settingsView.noticeText?.stringValue == "Couldn’t choose an app.")
    }

    // MARK: Search results' columns

    // Browsing has no columns (the List's header chooses them) and no row sets the options searches start with, which are
    // the ones last chosen in a search field.
    @Test func browsingHasNoColumnsNorSearchOptions() throws {
        #expect(SettingsTab.allCases == [.general, .browsing, .previews, .files, .shortcuts])
        let (controller, recorder) = Kit.make(tab: .browsing)
        let titles = views("settings.row.title", in: controller.settingsView).compactMap {
            ($0 as? NSTextField)?.stringValue
        }
        for gone in ["Search in", "Match as", "Search subfolders", "Typing filters by"] {
            #expect(!titles.contains(gone), "\(gone)")
        }
        // The columns are chosen on the List's header, not here.
        #expect(!Kit.lists(in: controller).contains { $0.label.hasPrefix("Columns") })
        #expect(recorder.saved.isEmpty)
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

    // The press on a favorite's icon scrolls the page before the release: the release still lands on
    // the button it pressed, and the grid opens under where the button went.
    @Test func aPressThatScrollsThePageStillOpensTheIconGrid() throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: home)
        }
        let (controller, _) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let window = try #require(controller.window)
        window.setContentSize(NSSize(width: 720, height: 250))
        window.contentView?.layoutSubtreeIfNeeded()
        controller.settingsView.layoutSubtreeIfNeeded()
        let icons = views("settings.favoriteIcon", in: controller.settingsView).compactMap { $0 as? FavoriteIconButton }
        let button = try #require(icons.first)
        let clip = try #require(button.enclosingScrollView?.contentView)
        #expect(clip.bounds.minY == 0)
        let location = button.convert(NSPoint(x: 13, y: 13), to: nil)
        button.beginPress(at: location)
        // The page moved under the pointer, and the press stayed the button's.
        #expect(clip.bounds.minY > 0)
        #expect(!button.bounds.contains(button.convert(location, from: nil)))
        button.release(at: location)
        #expect(controller.popovers.view is FavoriteIconGrid)
        controller.popovers.close(returnFocus: false)
        // A release that really left the button is no click.
        button.beginPress(at: button.convert(NSPoint(x: 13, y: 13), to: nil))
        button.release(at: button.convert(NSPoint(x: 13, y: 200), to: nil))
        #expect(!controller.popovers.isOpen)
    }

    // A settings row keeps its line in its height (a row of a pop-up is 41, the last 40).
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
            $0.favorites = Favorites.defaults(homePath: "/Users/demo")
        }
        let (controller, _) = Kit.make(tab: .browsing, preferences: preferences)
        let favorites = try Kit.list("Favorites", in: controller)
        let names = views("settings.list.name", in: favorites).compactMap { $0 as? FlushTextField }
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

    // A press on a favorite's icon focuses the button in the row, so the row is selected
    // and the list shows the accent
    @Test func aPressOnAFavoritesIconSelectsItsRowWithTheAccent() async throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: home)
        }
        let (controller, _) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let list = try Kit.list("Favorites", in: controller)
        let icons = list.rows.compactMap { $0.spec.leading as? FavoriteIconButton }
        #expect(list.selectedIndex == nil)
        icons[0].focusForPress()
        Kit.click(icons[0])
        #expect(controller.window?.firstResponder === icons[0])
        #expect(list.selectedIndex == 0)
        #expect(list.rows[0].showsAccent)
        #expect(icons[0].onSelection)
        #expect(controller.popovers.view is FavoriteIconGrid)
        // Escape closes the grid and leaves the keyboard on the button: the row keeps the accent.
        #expect(controller.handle(Kit.key(Kit.escape.0, code: Kit.escape.1, window: controller.window)))
        #expect(!controller.popovers.isOpen)
        await Kit.settle()
        #expect(list.rows[0].showsAccent)
        // The keyboard reaching another icon selects that row; leaving the list keeps the selection, without accent.
        controller.window?.makeFirstResponder(icons[2])
        await Kit.settle()
        #expect(list.selectedIndex == 2)
        #expect(list.rows[2].showsAccent)
        controller.window?.makeFirstResponder(nil)
        await Kit.settle()
        #expect(list.selectedIndex == 2)
        #expect(!list.rows[2].showsAccent && list.rows[2].isSelected)
    }

    // A press on the icon of a favorite cut by the window's bottom brings its row into view, the
    // page going as far as it can toward centring it, so the grid then hangs under the button
    // (the page moves 195 up, to its end).
    // The rows are made anew with the icon chosen: the keyboard stays on the row's new button, so the row keeps the
    // accent and the keys go on working.
    @Test func choosingAFavoritesIconLeavesTheKeyboardOnItsRow() throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: home)
        }
        let (controller, _) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let list = try Kit.list("Favorites", in: controller)
        let icons = list.rows.compactMap { $0.spec.leading as? FavoriteIconButton }
        icons[1].focusForPress()
        Kit.click(icons[1])
        let grid = try #require(controller.popovers.view as? FavoriteIconGrid)
        let star = try #require(grid.cells.first { $0.icon == .star })
        Kit.click(star)
        let now = try #require(list.rows[1].spec.leading as? FavoriteIconButton)
        #expect(now !== icons[1] && now.icon == .star)
        #expect(controller.window?.firstResponder === now)
        #expect(list.hasFocus)
        #expect(list.selectedIndex == 1)
        #expect(list.rows[1].listFocused)
    }

    @Test func aPressOnACutFavoritesIconScrollsItsRowIntoView() throws {
        let home = "/Users/demo"
        let preferences = AppPreferences.defaults(theme: .light).with {
            $0.favorites = Favorites.defaults(homePath: home)
        }
        let (controller, _) = Kit.make(tab: .browsing, preferences: preferences, homePath: home)
        let list = try Kit.list("Favorites", in: controller)
        let icons = list.rows.compactMap { $0.spec.leading as? FavoriteIconButton }
        let scroll = controller.settingsView.scroll
        let clip = scroll.contentView
        let document = try #require(scroll.documentView)
        let row = list.rows[0]
        // The page scrolled so the row is cut at the edge.
        let cut = row.convert(row.bounds, to: document).midY
        clip.scroll(to: NSPoint(x: 0, y: cut))
        scroll.reflectScrolledClipView(clip)
        #expect(clip.bounds.minY == cut)
        #expect(!clip.bounds.contains(row.convert(row.bounds, to: clip)))
        icons[0].focusForPress()
        Kit.click(icons[0])
        #expect(clip.bounds.minY != cut)
        #expect(clip.bounds.contains(row.convert(row.bounds, to: clip)))
        #expect(controller.popovers.view is FavoriteIconGrid)
        // A press on an icon whose row is wholly in view leaves the page where it is.
        controller.popovers.close(returnFocus: false)
        let second = list.rows[1].convert(list.rows[1].bounds, to: document)
        let middle = max(0, min(document.frame.height - clip.bounds.height, second.midY - clip.bounds.height / 2))
        clip.scroll(to: NSPoint(x: 0, y: middle))
        scroll.reflectScrolledClipView(clip)
        #expect(clip.bounds.contains(list.rows[1].convert(list.rows[1].bounds, to: clip)))
        icons[1].focusForPress()
        #expect(clip.bounds.minY == middle)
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
