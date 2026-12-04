import Foundation

/// File Trail's guide on the web (`site/` in the repository, published with GitHub Pages): Help ▸ File Trail Help and
/// the window of the first launch open it in the browser. It is on the web so its pictures stay out of the app.
public enum HelpSite {
    public static let address = "https://mdemirhan.github.io/filetrailnative/"
    public static let url = URL(string: address)!

    /// The guide's page for each of Help's topics, which the topic's Open in the Guide opens. `site/app-links.json`
    /// lists the same pages, so the site's build fails if one of them goes, and a test checks that the two agree.
    public static let topicPages: [HelpTopicID: String] = [
        .navigation: "getting-started.html",
        .search: "finding-files.html",
        .files: "copy-and-move.html",
        .tabs: "tabs.html",
        .views: "views.html",
        .photos: "photos.html",
        .reading: "reading.html",
        .renaming: "renaming.html",
        .sizes: "sizes.html",
        .shortcuts: "keys.html",
    ]

    /// The guide's places each section of Help links to, in the topics' order, each once.
    public static var sectionPages: [String] {
        var seen = Set<String>()
        return HelpContent.topics.flatMap(\.sections).compactMap(\.guide).filter { seen.insert($0).inserted }
    }

    /// The guide's page and section for a section of Help.
    public static func url(forSection guide: String) -> URL {
        URL(string: address + guide)!
    }

    /// The guide's page for a topic.
    public static func url(for topic: HelpTopicID) -> URL {
        URL(string: address + (topicPages[topic] ?? ""))!
    }

    public static let openTopicTitle = "Open in the Guide"
    /// A section's link to its place in the guide.
    public static let sectionLinkTitle = "Guide ↗"
}

/// The window File Trail shows once, at its first launch: a few things to try, and the way to the guide.
public enum WelcomeText {
    public static let windowTitle = "Welcome to File Trail"
    public static let title = "Welcome to File Trail"
    public static let subtitle = "A few things to try first. The guide shows the rest, with pictures."

    public struct Item: Equatable, Sendable {
        /// An SF Symbol.
        public var symbol: String
        public var title: String
        /// What the item does, `{command}` standing for a command's keys as Help writes them.
        public var detail: String
    }

    public static let items: [Item] = [
        Item(
            symbol: "line.3.horizontal.decrease", title: "Type to filter",
            detail: "Start typing in any folder to narrow it. {focusFileSearch} searches every folder inside it."),
        Item(
            symbol: "rectangle.split.2x1", title: "Two panes",
            detail: "{toggleTwoPanes} splits a tab in two. {copyToOtherPane} copies the selection across, "
                + "{moveToOtherPane} moves it."),
        Item(
            symbol: "scissors", title: "Cut and paste files",
            detail: "{cut} and {paste} move files. {addToCopied} and {addToCut} gather them "
                + "from several folders first."),
        Item(
            symbol: "eye", title: "Look inside",
            detail: "{viewFile} shows a file in the pane: photos, code, PDFs and more. "
                + "{showCommandPalette} finds any command by name."),
    ]

    /// The item's line with each command's keys as they are now.
    public static func detail(_ item: Item, _ display: ShortcutDisplay = .defaults) -> String {
        HelpContent.fillShortcutMentions(item.detail, display)
    }

    public static let openGuide = "Open the Guide"
    public static let close = "Close"
    public static let footer = "Help ▸ File Trail Help opens the guide at any time."
}
