// A picture's rating as the viewer writes it: gold stars, or a red ✕ for a picture rejected
import AppKit
import FTFoundation

/// The stars the viewer's bar, Compare's captions and the info over a picture write after a picture's name: the stars
/// it has in gold, or ✕ in red for a picture another app rejected (the owner, 2026-12-03, the ratings mock).
enum RatingText {
    /// The gold of the stars: it reads on the bar's light and dark looks and on the captions' dark glass.
    static let gold = NSColor(srgbRed: 224 / 255, green: 164 / 255, blue: 0, alpha: 1)

    static func attributed(_ rating: XMPRating, font: NSFont) -> NSAttributedString {
        switch rating {
        case .rejected:
            NSAttributedString(
                string: rating.stars,
                attributes: [
                    .font: NSFont.systemFont(ofSize: font.pointSize, weight: .bold),
                    .foregroundColor: NSColor.systemRed,
                ])
        case .stars:
            NSAttributedString(
                string: rating.stars, attributes: [.font: font, .foregroundColor: gold, .kern: 1])
        }
    }
}
