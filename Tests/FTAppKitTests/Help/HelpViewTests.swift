import AppKit
import FTFoundation
import Testing

@testable import FTAppKit

@MainActor
@Suite struct HelpViewTests {
    private func make(
        topic: HelpTopicID = .navigation, layout: SinglePanelLayout? = nil, shortcuts: ShortcutDisplay = .defaults,
        size: NSSize = NSSize(width: 900, height: 680), topInset: CGFloat? = nil
    ) -> HelpView {
        _ = NSApplication.shared
        let view = HelpView(shortcuts: shortcuts, layoutMode: layout, initialTopic: topic, topInset: topInset)
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        return view
    }

    /// Types into Search help, as typing does.
    private func type(_ text: String, in view: HelpView) {
        view.searchField.input.stringValue = text
        view.searchField.controlTextDidChange(
            Notification(name: NSControl.textDidChangeNotification, object: view.searchField.input))
        view.layoutSubtreeIfNeeded()
    }

    private func pressEscape(in view: HelpView) -> Bool {
        let field = view.searchField
        return field.control(
            field.input, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:)))
    }

    private func titles(_ view: HelpView) -> [String] { texts("help.pageTitle", in: view) }
    private func headings(_ view: HelpView) -> [String] { texts("help.sectionTitle", in: view) }
    private func shortcutTexts(_ view: HelpView) -> [String] { texts("help.shortcutRow.description", in: view) }

    // Code in a sentence sits on its line: raised as the words beside it are, in every text of every topic.
    @Test func codeSitsOnTheLineOfTheTextAroundIt() {
        for topic in HelpTopicID.allCases {
            let view = make(topic: topic)
            var texts: [ThemedText] = []
            func collect(_ view: NSView) {
                if let text = view as? ThemedText { texts.append(text) }
                view.subviews.forEach(collect)
            }
            collect(view)
            for text in texts {
                let string = text.attributedStringValue
                var offsets = Set<CGFloat>()
                var fixedPitch = false
                string.enumerateAttributes(in: NSRange(location: 0, length: string.length)) { attributes, _, _ in
                    offsets.insert((attributes[.baselineOffset] as? CGFloat) ?? 0)
                    if (attributes[.font] as? NSFont)?.isFixedPitch == true { fixedPitch = true }
                }
                guard fixedPitch else { continue }
                #expect(offsets.count == 1, "\(topic): \(string.string.prefix(40)) has offsets \(offsets)")
            }
        }
    }

    @Test func exposesTheSelectedLayoutMode() {
        #expect(make(layout: .compact).layoutMode == .compact)
        #expect(make(layout: .narrow).layoutMode == .narrow)
        // Without one it follows the width.
        #expect(make(size: NSSize(width: 1280, height: 680)).layoutMode == .wide)
        #expect(make(size: NSSize(width: 920, height: 680)).layoutMode == .narrow)
        #expect(make(size: NSSize(width: 640, height: 680)).layoutMode == .compact)
    }

    // Help doesn't describe the tab and panel gestures the system's tab bar and customizing sheet replaced.
    @Test func saysNothingOfTheTabAndPanelGesturesTheSystemReplaced() {
        let text = HelpContent.topics.flatMap(\.sections).flatMap(\.rows).map(\.description).joined(separator: "\n")
        for gone in [
            "Duplicate Tab, Move Tab", "onto a tab", "over the tab", "or on a tab", "from the panel", "far right",
        ] {
            #expect(!text.contains(gone), "\(gone)")
        }
    }

    @Test func listsEveryTopicAndOpensOnTheFirstOne() {
        let view = make()
        #expect(
            view.topicTitles == [
                "Getting around", "Finding files", "Copying and moving", "Tabs and panes", "Views", "Photos",
                "Reading files", "Rename and convert", "Sizes and info", "Keyboard shortcuts",
            ])
        #expect(view.currentTopic == .navigation)
        #expect(titles(view) == ["Getting around"])
        #expect(views("help.topic", in: view).count == 10)
        #expect(views("help.search", in: view).count == 1)
    }

    @Test func showsATopicsExplanationsFollowedByItsShortcuts() {
        let view = make()
        view.clickTopic(.search)
        view.layoutSubtreeIfNeeded()

        #expect(titles(view) == ["Finding files"])
        #expect(headings(view).contains("Glob patterns"))
        // Patterns are shown as code, with what they match beside them.
        let labels = views("help.row.label", in: view).compactMap { $0 as? ThemedText }
        let pattern = labels.first { $0.stringValue == "*.{jpg,png,gif}" }
        #expect(pattern != nil)
        let font = pattern?.attributedStringValue.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(font?.isFixedPitch == true)
        #expect(texts("help.row.description", in: view).contains("Any of several endings"))
        // Backticks in the text become inline code.
        let inline = (views("help.row.description", in: view) + views("help.note", in: view)).compactMap {
            $0 as? ThemedText
        }
        .contains { field in
            var found = false
            let text = field.attributedStringValue
            text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
                if (value as? NSFont)?.isFixedPitch == true, text.attributedSubstring(from: range).string == "**/" {
                    found = true
                }
            }
            return found
        }
        #expect(inline)
        // The topic's own shortcuts close the page; others stay on their topics.
        #expect(headings(view).last == "Shortcuts")
        #expect(shortcutTexts(view).contains("Search the folder you are in, and the folders inside it"))
        #expect(!shortcutTexts(view).contains("Move the selected items to the Trash"))
    }

    @Test func listsEveryShortcutOnTheKeyboardShortcutsPageGroupedByTopic() {
        let view = make(topic: .shortcuts)
        // In the topics' order, down the first column and on down the second.
        #expect(
            view.page?.sections.map(\.heading.stringValue) == [
                "Getting around", "Finding files", "Copying and moving", "Tabs and panes", "Views", "Photos",
                "Reading files", "Rename and convert", "Sizes and info",
            ])
        let shown = shortcutTexts(view)
        for item in HelpContent.listShortcuts() { #expect(shown.contains(item.description), "\(item.description)") }
        // Nothing leads to Settings unless the window offers it.
        #expect(views("help.action", in: view).isEmpty)
    }

    @Test func showsTheKeysChosenInSettingsAndLeadsThereToChangeThem() {
        let overrides: JSONNode = .object([
            "duplicateSelection": .array([.string("Cmd+Shift+D")]), "newTab": .array([]),
        ])
        let display = ShortcutDisplay(shortcuts: ShortcutCommands.resolve(overrides))
        let view = make(topic: .shortcuts, shortcuts: display)
        var customized = 0
        view.onCustomizeShortcuts = { customized += 1 }
        view.layoutSubtreeIfNeeded()

        let row = views("help.shortcutRow", in: view).first {
            texts("help.shortcutRow.description", in: $0) == ["Make a copy of each selected item beside it"]
        }
        #expect(row.map { texts("help.keycap", in: $0) } == ["⇧", "⌘", "D"])
        #expect(!shortcutTexts(view).contains("Open a new tab on the folder you are in"))

        (views("help.action", in: view).first as? SystemButton)?.perform()
        #expect(customized == 1)

        // A sentence that named the key names the menu item instead.
        view.clickTopic(.tabs)
        view.layoutSubtreeIfNeeded()
        #expect(
            texts("help.row.description", in: view).contains {
                $0.hasPrefix("File > New Tab opens a tab on the folder you are in")
            })
    }

    // (a plus key of Copy the path instead of Zoom in)
    @Test func rendersShortcutKeysAsSeparateKeycapsAndPreservesTrailingPlusKeys() {
        let overrides: JSONNode = .object(["copyPath": .array([.string("Cmd+Plus")])])
        let view = make(
            topic: .files, shortcuts: ShortcutDisplay(shortcuts: ShortcutCommands.resolve(overrides)))
        let row = views("help.shortcutRow", in: view).first {
            texts("help.shortcutRow.description", in: $0) == ["Copy the selected items’ paths as text"]
        }
        #expect(row.map { texts("help.keycap", in: $0) } == ["⌘", "+"])
        #expect(views("help.keycap", in: view).count > 4)
        #expect(ShortcutLabels.parts("Cmd+Shift+G") == ["⇧", "⌘", "G"])
        #expect(ShortcutLabels.parts("Cmd+Option+C") == ["⌥", "⌘", "C"])
    }

    @Test func searchesAcrossAllTopicsAndShortcutsAndEscapeClearsTheSearch() {
        let view = make()
        type("trash", in: view)

        #expect(titles(view) == ["Results for “trash”"])
        // Rows and shortcuts from Copying and moving, and none from topics that don't speak of the Trash.
        #expect(headings(view).contains("Copying and moving"))
        let hits = texts("help.row.label", in: view) + shortcutTexts(view)
        #expect(hits.filter { $0 == "Move to Trash" }.count == 1)
        #expect(hits.contains("Move the selected items to the Trash"))
        #expect(!headings(view).contains("Views"))
        // While searching, no topic is marked as the current page.
        #expect(view.currentTopic == nil)
        #expect(view.isSearching)

        // The shortcut as written also matches.
        type("cmd+f", in: view)
        #expect(shortcutTexts(view).contains("Search the folder you are in, and the folders inside it"))

        type("zzzz", in: view)
        #expect(texts("help.intro", in: view).contains { $0.hasPrefix("Nothing in Help matches") })
        #expect(texts("help.intro", in: view) == ["Nothing in Help matches. Try a shorter or different word."])

        // Escape clears the search instead of leaving Help.
        #expect(pressEscape(in: view))
        #expect(view.query.isEmpty)
        #expect(titles(view) == ["Getting around"])
        // With nothing to clear, Escape passes through.
        #expect(!pressEscape(in: view))
    }

    @Test func choosingATopicLeavesSearchResults() {
        let view = make()
        type("view", in: view)
        #expect(view.isSearching)

        view.clickTopic(.views)
        view.layoutSubtreeIfNeeded()

        #expect(view.query.isEmpty)
        #expect(titles(view) == ["Views"])
        #expect(view.currentTopic == .views)
    }

    @Test func tellsWhichPageIsOnScreenSoHelpCanOpenOnItAgain() {
        let view = make(topic: .search)
        var told: [HelpTopicID] = []
        view.onTopicChange = { told.append($0) }
        view.announceTopic()
        #expect(titles(view) == ["Finding files"])
        #expect(told.last == .search)

        view.clickTopic(.files)
        #expect(told.last == .files)
        // Choosing the page already shown tells nothing new.
        view.clickTopic(.files)
        #expect(told == [.search, .files])
    }

    // A topic asked for while Help is open replaces the whole view
    @Test func aTopicAskedForReplacesTheSearchAndTheScroll() {
        let view = make()
        type("trash", in: view)
        view.show(topic: .shortcuts)
        view.layoutSubtreeIfNeeded()
        #expect(view.query.isEmpty)
        #expect(titles(view) == ["Keyboard shortcuts"])
        #expect(view.currentTopic == .shortcuts)
    }

    // The sidebar is 208 wide (188 narrow); compact moves the topics above the page
    @Test func laysTheSidebarOutByLayoutMode() {
        let wide = make(layout: .wide)
        #expect(wide.sidebar.frame.width == 208)
        #expect(wide.topicButtons.map(\.frame.height) == Array(repeating: 28, count: 10))
        // 12 in, a field of 24, 10, then topics of 28 with 1 between.
        #expect(wide.searchField.frame == NSRect(x: 10, y: 12, width: 187, height: 24))
        #expect(wide.topicButtons.map(\.frame.minY) == [46, 75, 104, 133, 162, 191, 220, 249, 278, 307])

        let narrow = make(layout: .narrow)
        #expect(narrow.sidebar.frame.width == 188)

        let compact = make(layout: .compact, size: NSSize(width: 640, height: 680))
        #expect(compact.sidebar.frame.width == 640)
        #expect(compact.sidebar.frame.minY == 0)
        #expect(compact.topicButtons.allSatisfy { $0.frame.minY >= 46 })
        // The page starts below the topics.
        #expect((compact.page?.frame.minY ?? 0) == 16)
    }

    // The window's sidebar runs under the traffic lights: its content and the page start 52 down
    @Test func startsTheContentUnderTheTrafficLightsInTheWindow() {
        let view = make(topInset: 52)
        #expect(view.searchField.frame.minY == 52)
        #expect(view.topicButtons.first?.frame.minY == 86)
        #expect(view.page?.frame.minY == 52)
    }

    // The content column is at most 720 wide, padded 28 at the sides
    @Test func holdsTheContentColumnTo720() {
        let view = make(layout: .wide, size: NSSize(width: 1600, height: 680))
        #expect(view.page?.frame.width == 720)
        #expect(view.page?.frame.minX == 28)
        let small = make(layout: .wide, size: NSSize(width: 700, height: 680))
        #expect((small.page?.frame.width ?? 0) <= 700 - 208 - 56)
    }

    // The keycaps are 21 tall and at least 22 wide
    @Test func drawsKeycapsOf21ByAtLeast22() {
        let view = make(topic: .shortcuts)
        let keycaps = views("help.keycap", in: view)
        #expect(!keycaps.isEmpty)
        #expect(keycaps.allSatisfy { $0.frame.height == 21 && $0.frame.width >= 22 })
    }

    // The two columns of the shortcuts page, groups kept whole
    @Test func putsTheShortcutGroupsInTwoColumnsWhenThereIsRoom() {
        let wide = make(topic: .shortcuts, layout: .wide, size: NSSize(width: 1400, height: 680))
        let headingFrames = views("help.sectionTitle", in: wide).map { rect($0, in: wide) }
        #expect(Set(headingFrames.map { $0.minX }).count == 2)
        let narrow = make(topic: .shortcuts, layout: .compact, size: NSSize(width: 560, height: 680))
        let narrowFrames = views("help.sectionTitle", in: narrow).map { rect($0, in: narrow) }
        #expect(Set(narrowFrames.map { $0.minX }).count == 1)
    }
}
