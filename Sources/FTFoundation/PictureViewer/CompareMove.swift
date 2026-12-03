// Compare's moves: the candidate made the select, and the two changed round
import Foundation

/// What Make Select and Swap do to Compare's two pictures, the select on the left and the candidate on the right.
public enum CompareMove: Sendable, Equatable {
    /// S: the candidate becomes the select, and the picture after it the candidate; the old select leaves Compare.
    case makeSelect
    /// ⇧S: the select and the candidate change sides.
    case swap

    /// The select and the candidate after the move. `pictures` are the pictures Compare steps through, in their order
    /// (the folder's, after the filter bar, or those of a selection stepped through); `same` tells whether two paths
    /// are one file.
    ///
    /// Make Select gives the candidate the picture after the new select, or, with none after it, the one before it,
    /// passing over the old select, which leaves; the candidate is nil where no other picture is left, and Compare
    /// ends on the new select. Nil where the candidate isn't among `pictures` (gone from the list), as there is
    /// nothing to step from.
    public func apply(
        select: String, candidate: String, pictures: [String], same: (String, String) -> Bool
    ) -> (select: String, candidate: String?)? {
        switch self {
        case .swap:
            return (candidate, select)
        case .makeSelect:
            guard let index = pictures.firstIndex(where: { same($0, candidate) }) else { return nil }
            func usable(_ path: String) -> Bool { !same(path, select) && !same(path, candidate) }
            let after = pictures[(index + 1)...].first(where: usable)
            let before = pictures[..<index].last(where: usable)
            return (candidate, after ?? before)
        }
    }
}
