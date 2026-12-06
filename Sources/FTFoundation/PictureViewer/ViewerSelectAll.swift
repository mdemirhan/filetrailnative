// What Select All selects in the Viewer view: what is in front, inside the one item shown, or the items
import Foundation

/// What Select All (⌘A) selects in the Viewer view (the owner, 2026-12-06): what is in front. With one item shown it
/// selects inside it, what Copy would then copy: the text of a text file, a PDF or a document, the text Live Text found
/// in a picture, or the whole picture as Select Area's area. With two or more shown together, Compare's two among
/// them, or none, the large area shows the selection itself, so it selects every item.
public enum ViewerSelectAll: Equatable, Sendable {
    /// Every item the filmstrip shows.
    case items
    /// The text of the file shown: its source or Markdown's Preview, a PDF's, or the document Quick Look shows.
    case text
    /// Every line Live Text found in the picture.
    case pictureText
    /// Select Area's area over the whole picture; `choosesTool`: Select Area is chosen first, as M would, from no
    /// pointer tool or the Zoom tool.
    case pictureArea(choosesTool: Bool)
    /// Nothing can be selected: a movie, a sound, a card, an empty text, a document Quick Look shows as pictures, as
    /// text that can't be selected or with no page in it, one it hasn't loaded, a picture not drawn yet or an animation, Live Text still
    /// finding the text or having found none, a folder with nothing in it.
    case nothing

    /// How many items the large area shows.
    public enum Shown: Equatable, Sendable {
        /// Nothing selected: "No Selection", or a folder with nothing in it.
        case none
        case one(Content)
        /// Two or more together, or Compare's two.
        case several
    }

    /// What the one item shown is.
    public enum Content: Equatable, Sendable {
        /// Text, as its source or as Markdown's Preview, a PDF, or a document Quick Look shows: each selects its own.
        case text
        case picture(Picture)
        /// A movie, a sound, a card (a folder, a file with no preview), a message, a file still being read, an empty
        /// text, or what Quick Look shows with no text in it.
        case other
    }

    /// What a picture shown alone allows.
    public struct Picture: Equatable, Sendable {
        /// The pane's pointer tool.
        public var pointer: PointerTool
        /// Whether this Mac reads text in pictures: a Live Text chosen where it doesn't is as no tool.
        public var readsText: Bool
        /// Whether Live Text shows text it found in the picture: false while it is finding it, and where it found none.
        public var showsText: Bool
        /// Whether Select Area can draw on the picture: a still picture, drawn.
        public var takesArea: Bool

        public init(pointer: PointerTool, readsText: Bool, showsText: Bool, takesArea: Bool) {
            self.pointer = pointer
            self.readsText = readsText
            self.showsText = showsText
            self.takesArea = takesArea
        }
    }

    /// What Select All selects with `shown` in the large area; `hasItems`: whether the filmstrip shows any item.
    public static func target(_ shown: Shown, hasItems: Bool) -> ViewerSelectAll {
        switch shown {
        case .none, .several:
            return hasItems ? .items : .nothing
        case .one(.text):
            return .text
        case .one(.other):
            return .nothing
        case .one(.picture(let picture)):
            // Live Text chosen selects its text, and only that: its text not found yet, or none, there is nothing to
            // select, and the tool chosen stays.
            if picture.pointer == .liveText, picture.readsText {
                return picture.showsText ? .pictureText : .nothing
            }
            guard picture.takesArea else { return .nothing }
            return .pictureArea(choosesTool: picture.pointer != .selectArea)
        }
    }
}
