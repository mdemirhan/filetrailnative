// The guide on the web: the pages the app links to are the ones the site's build checks
import FTFoundation
import Foundation
import Testing

@Suite struct HelpSiteTests {
    private static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    // Every topic has a page of the guide, and site/app-links.json lists those pages and no others, so the site's
    // build fails when one of them is gone
    @Test func everyTopicLinksToAPageTheSiteChecks() throws {
        let data = try Data(contentsOf: Self.repo.appendingPathComponent("site/app-links.json"))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let listed = try #require(object["topics"] as? [String: String])
        let linked = Dictionary(uniqueKeysWithValues: HelpSite.topicPages.map { ($0.key.rawValue, $0.value) })
        #expect(listed == linked)
        #expect(Set(HelpSite.topicPages.keys) == Set(HelpTopicID.allCases))
    }

    @Test func aTopicsAddressIsTheGuidesWithItsPage() {
        #expect(
            HelpSite.url(for: .search).absoluteString
                == "https://mdemirhan.github.io/filetrailnative/finding-files.html#search")
        #expect(HelpSite.url(for: .shortcuts).absoluteString == "https://mdemirhan.github.io/filetrailnative/keys.html")
    }
}
