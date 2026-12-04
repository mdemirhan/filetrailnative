// The window of the first launch, the guide on the web it points to, and when the app shows it
import AppKit
import FTFoundation
import Foundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct WelcomeWindowTests {
    // File Trail Help opens the guide on the web in the browser, and no window of the app's
    @Test func fileTrailHelpOpensTheGuideOnTheWeb() {
        let (pages, _) = PageWindowsTests.make()
        var opened: [URL] = []
        pages.openURL = { opened.append($0) }
        pages.openOnlineHelp()
        #expect(opened == [URL(string: "https://mdemirhan.github.io/filetrailnative/")!])
        #expect(pages.helpWindow == nil)
    }

    // 500 wide and not resizable, Esc closes it, and Return is Open the Guide; four things to try, each with the keys
    // its commands have
    @Test func showsFourThingsToTryWithTheirKeys() throws {
        let (pages, _) = PageWindowsTests.make()
        pages.openWelcome()
        let welcome = try #require(pages.welcomeWindow)
        let window = try #require(welcome.window)
        #expect(window.title == "Welcome to File Trail")
        #expect(window.contentRect(forFrameRect: window.frame).width == 500)
        #expect(!window.styleMask.contains(.resizable))
        #expect((window as? PageWindow)?.closesOnEscape == true)
        #expect(welcome.wasPresented)
        #expect(!window.isVisible)
        #expect(welcome.welcomeView.guideButton.keyEquivalent == "\r")
        #expect(welcome.welcomeView.guideButton.title == "Open the Guide")
        let items = welcome.welcomeView.items
        #expect(items.map(\.title) == ["Type to filter", "Two panes", "Cut and paste files", "Look inside"])
        #expect(
            items.map(\.detail) == [
                "Start typing in any folder to narrow it. ⌘F searches every folder inside it.",
                "⌘\\ splits a tab in two. F5 copies the selection across, F6 moves it.",
                "⌘X and ⌘V move files. ⌃⌘C and ⌃⌘X gather them from several folders first.",
                "Space shows a file in the pane: photos, code, PDFs and more. ⇧⌘P finds any command by name.",
            ])
        // Every line fits: the window is as high as what it shows.
        welcome.welcomeView.layoutSubtreeIfNeeded()
        let bottom = welcome.welcomeView.subviews.map(\.frame.maxY).max() ?? 0
        #expect(bottom <= welcome.welcomeView.bounds.height)
        // Asked again while open, it is the same window.
        pages.openWelcome()
        #expect(pages.welcomeWindow === welcome)
        welcome.close()
        #expect(pages.welcomeWindow == nil)
    }

    // The keys it names are the ones chosen in Settings
    @Test func namesTheKeysChosenInSettings() throws {
        var preferences = AppPreferences.defaults()
        var bindings = ShortcutCommands.defaultBindings
        bindings[.copyToOtherPane] = ["F7"]
        preferences.shortcutOverrides = ShortcutCommands.overrides(for: bindings)
        let (pages, _) = PageWindowsTests.make(preferences)
        pages.openWelcome()
        let welcome = try #require(pages.welcomeWindow)
        #expect(welcome.welcomeView.items[1].detail.contains("F7 copies the selection across"))
        welcome.close()
    }

    // Open the Guide opens the guide and closes the window; Close only closes it
    @Test func openTheGuideOpensItAndCloses() throws {
        let (pages, _) = PageWindowsTests.make()
        var opened: [URL] = []
        pages.openURL = { opened.append($0) }
        pages.openWelcome()
        try #require(pages.welcomeWindow).welcomeView.guideButton.perform()
        #expect(opened == [HelpSite.url])
        #expect(pages.welcomeWindow == nil)

        pages.openWelcome()
        try #require(pages.welcomeWindow).welcomeView.closeButton.perform()
        #expect(opened.count == 1)
        #expect(pages.welcomeWindow == nil)
    }

    // It comes at the first launch only, before the first window has set up the favorites, and never in a run a
    // script drives, which starts from nothing every time
    @Test func comesAtTheFirstLaunchOnly() {
        var preferences = AppPreferences.defaults()
        #expect(!preferences.favoritesInitialized)
        #expect(AppDelegate.showsWelcome(preferences: preferences, arguments: []))
        #expect(!AppDelegate.showsWelcome(preferences: preferences, arguments: ["--automation", "scene.json"]))
        #expect(!AppDelegate.showsWelcome(preferences: preferences, arguments: ["--snapshot", "window.png"]))
        preferences.favoritesInitialized = true
        #expect(!AppDelegate.showsWelcome(preferences: preferences, arguments: []))
    }
}
