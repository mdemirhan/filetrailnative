// The Rename sheet's fixed text: the preview's row limit, the example date, the modes, the date tokens, the
// pop-ups' choices, the note under each row and the footer's line.
import Foundation

/// What the Rename sheet for several items says: its title, its choices, each row's note and the footer's summary.
public enum BatchRenameSheetText {
    /// Rows drawn in the preview; the counts below it always cover every item.
    public static let previewRowLimit = 1_000
    /// The date the example under the date options is written for.
    public static let exampleDate: LocalDateTime = "2026-05-14T18:02:11"

    /// In the order the segments show them.
    public static let modes: [(mode: BatchRenameMode, label: String)] = [
        (.replace, "Replace Text"), (.add, "Add Text"), (.format, "Format"), (.changeCase, "Change Case"),
    ]

    /// The radio group's name.
    public static let modeGroupLabel = "How to rename"

    /// "Rename 1,234 Items"; one item comes here only to be tried again after a rename of several.
    public static func title(count: Int) -> String {
        "Rename \(FormatLocale.count(count)) \(count == 1 ? "Item" : "Items")"
    }

    /// The default button: "Rename N Items" once something will be renamed and it may be, else "Rename".
    public static func renameButton(renameCount: Int, canRename: Bool) -> String {
        guard renameCount > 0, canRename else { return "Rename" }
        return "Rename \(FormatLocale.count(renameCount)) \(renameCount == 1 ? "Item" : "Items")"
    }

    /// The line under the last row drawn: "and 5 more".
    public static func moreRows(_ count: Int) -> String {
        "and \(FormatLocale.count(count)) more"
    }

    // MARK: Choices

    /// One choice of a pop-up: the setting's value and what the pop-up says.
    public struct Choice<Value: Equatable & Sendable>: Equatable, Sendable {
        public var value: Value
        public var title: String
    }

    public static let applyToChoices: [Choice<BatchRenameApplyTo>] = [
        .init(value: .name, title: "Name"), .init(value: .extensionPart, title: "Extension"),
        .init(value: .both, title: "Name and Extension"),
    ]
    /// With a name taken, `.block` renames none of the items until the taken names are fixed.
    public static let onConflictChoices: [Choice<BatchRenameOnConflict>] = [
        .init(value: .number, title: "Add a Number"), .init(value: .skip, title: "Skip Those Items"),
        .init(value: .block, title: "Rename None"),
    ]
    public static let whereChoices: [Choice<BatchRenameWhere>] = [
        .init(value: .after, title: "after name"), .init(value: .before, title: "before name"),
    ]
    public static let nameFormatChoices: [Choice<BatchRenameNameFormat>] = [
        .init(value: .index, title: "Name and Index"), .init(value: .counter, title: "Name and Counter"),
        .init(value: .date, title: "Name and Date"),
    ]
    public static let separatorChoices: [Choice<BatchRenameSeparator>] = [
        .init(value: .space, title: "Space"), .init(value: .hyphen, title: "Hyphen (-)"),
        .init(value: .underscore, title: "Underscore (_)"), .init(value: .none, title: "None"),
    ]
    public static let dateSourceChoices: [Choice<BatchRenameDateSource>] = [
        .init(value: .created, title: "Date Created"), .init(value: .modified, title: "Date Modified"),
        .init(value: .taken, title: "Date Taken"), .init(value: .today, title: "Today"),
    ]
    public static let dateSeparatorChoices: [Choice<BatchRenameDateSeparator>] = [
        .init(value: .hyphen, title: "Hyphen (-)"), .init(value: .underscore, title: "Underscore (_)"),
        .init(value: .dot, title: "Period (.)"), .init(value: .space, title: "Space"),
        .init(value: .none, title: "None"),
    ]
    /// Digits is saved as a number from 2 to 5 or `auto`, never as the pop-up's text.
    public static let digitsChoices: [Choice<BatchRenameDigits>] = [
        .init(value: .auto, title: "As Many as Needed"), .init(value: .fixed(2), title: "2"),
        .init(value: .fixed(3), title: "3"), .init(value: .fixed(4), title: "4"), .init(value: .fixed(5), title: "5"),
    ]
    public static let caseChoices: [Choice<BatchRenameCase>] = [
        .init(value: .lower, title: "lowercase"), .init(value: .upper, title: "UPPERCASE"),
        .init(value: .title, title: "Title Case"),
    ]

    /// The date formats, each written with the separator chosen ("YYYYMMDD"), then Custom….
    public static func dateFormatChoices(separator: BatchRenameDateSeparator) -> [Choice<BatchRenameDateFormat>] {
        BatchRenameDateFormat.offered.map {
            Choice(value: $0, title: BatchRename.describeDateFormat($0, separator: separator))
        } + [Choice(value: .custom, title: "Custom\u{2026}")]
    }

    // MARK: Date pattern

    /// What each date token puts in a name, shown for the date the example is written for.
    public static func tokenName(_ token: BatchRenameDateToken) -> String {
        switch token {
        case .year4: "Year (2026)"
        case .year2: "Year (26)"
        case .month: "Month (05)"
        case .day: "Day (14)"
        case .hour: "Hour, 24-hour (18)"
        case .minute: "Minutes (02)"
        case .second: "Seconds (11)"
        }
    }

    /// The tokens in the order their buttons show them.
    public static let tokens: [BatchRenameDateToken] = [.year4, .year2, .month, .day, .hour, .minute, .second]

    public static let insertLabel = "Insert"
    public static let bracketsNote = "Text in [brackets] is kept as typed"

    /// "Example: …": the custom pattern applied to the example date.
    public static func example(_ settings: BatchRenameSettings) -> String {
        "Example: \(BatchRename.formatDate(exampleDate, settings))"
    }

    // MARK: Notes

    public static let regexHint = "Use $1, $2\u{2026} or $<name> for groups, $& for the whole match"
    public static let extensionAdvice = "Changing an extension can change the app a file opens in."
    public static let namesOnlyNote = "Names only: extensions are kept"
    public static let noChange = "No change"
    public static let becomes = ", becomes "
    public static let notRenamed = ", not renamed"
    public static let inspectFailure = "File Trail couldn\u{2019}t read the items to check their new names."

    // MARK: Rows

    /// How a row's note is drawn.
    public enum NoteTone: String, Equatable, Sendable {
        case danger, muted, warning
    }

    public struct RowNote: Equatable, Sendable {
        public var text: String
        public var tone: NoteTone
    }

    /// What is said under an item's new name, if anything.
    public static func describeRow(_ item: BatchRenamePlanItem) -> RowNote? {
        switch item {
        case .unchanged:
            return nil
        case .rename(_, _, let addedNumber, let numberedForItemInBatch, let usedCreatedForTaken, let becomesHidden):
            if becomesHidden {
                return RowNote(text: "Starts with \u{201C}.\u{201D}: it will be hidden", tone: .warning)
            }
            if addedNumber != nil {
                return RowNote(
                    text: numberedForItemInBatch
                        ? "Same new name as another item: a number is added" : "That name is taken: a number is added",
                    tone: .muted)
            }
            if usedCreatedForTaken {
                return RowNote(text: "No date taken: the date created is used", tone: .muted)
            }
            return nil
        case .problem(_, _, let problem):
            switch problem {
            case .invalid(let message):
                return RowNote(text: message, tone: .danger)
            case .taken(let byItemInBatch):
                return RowNote(
                    text: byItemInBatch
                        ? "Another item here would get this name" : "An item in this folder already has this name",
                    tone: .danger)
            case .skippedTaken:
                return RowNote(text: "Left as it is: the name is taken", tone: .muted)
            case .cannotRename(let message):
                return RowNote(text: "Left as it is: \(message)", tone: .muted)
            }
        }
    }

    /// What is said under the new name of a picture whose own name was free but a sidecar's, taking its new name, was
    /// not.
    public static func describeSidecarHeld(_ item: BatchRenamePlanItem) -> RowNote? {
        switch item {
        case .rename(_, _, .some, _, _, _):
            return RowNote(text: "A sidecar\u{2019}s new name is taken: a number is added", tone: .muted)
        case .problem(_, _, .taken):
            return RowNote(text: "A sidecar\u{2019}s new name is taken", tone: .danger)
        case .problem(_, _, .skippedTaken):
            return RowNote(text: "Left as it is: a sidecar\u{2019}s new name is taken", tone: .muted)
        default:
            return describeRow(item)
        }
    }

    /// What is said under a sidecar's new name: why it is held with its picture when its own name is what is taken
    /// (`held`).
    public static func describeSidecar(_ item: BatchRenamePlanItem, held: Bool) -> RowNote? {
        guard held, case .problem(_, _, let problem) = item else { return nil }
        switch problem {
        case .taken: return RowNote(text: "An item in this folder already has this name", tone: .danger)
        case .skippedTaken: return RowNote(text: "Left as it is: the name is taken", tone: .muted)
        default: return nil
        }
    }

    /// What is said under the name a copy of a sidecar takes, which pictures share: the picture that keeps the sidecar
    /// itself, by its name once renamed (a RAW renamed beside its JPEG takes a copy, and the JPEG keeps the sidecar).
    public static func describeSidecarCopy(keptBy picture: String) -> RowNote {
        RowNote(text: "A copy: \u{201C}\(picture)\u{201D} keeps the sidecar", tone: .muted)
    }

    /// How a row is drawn as a whole.
    public enum RowTone: Equatable, Sendable {
        case plain
        /// To fix before anything is renamed: tinted as danger.
        case danger
        /// Left as it is on purpose: its new name struck through.
        case skipped
    }

    public static func rowTone(_ item: BatchRenamePlanItem) -> RowTone {
        guard case .problem(_, _, let problem) = item else { return .plain }
        switch problem {
        case .skippedTaken, .cannotRename: return .skipped
        case .invalid, .taken: return .danger
        }
    }

    /// The new name and its pieces, nil for an item left unchanged ("No change").
    public static func newName(_ item: BatchRenamePlanItem) -> (name: String, segments: [NameSegment])? {
        switch item {
        case .unchanged: nil
        case .rename(let name, let segments, _, _, _, _): (name, segments)
        case .problem(let name, let segments, _): (name, segments)
        }
    }

    /// What a screen reader reads of a row: the old name, ", becomes ", the new one (", not renamed" when left).
    public static func accessibilityText(oldName: String, item: BatchRenamePlanItem) -> String {
        guard let new = newName(item) else { return oldName + becomes + noChange }
        let note = describeRow(item).map { " \($0.text)" } ?? ""
        let skipped = rowTone(item) == .skipped ? notRenamed : ""
        return oldName + becomes + new.name + skipped + note
    }

    // MARK: Summary

    public struct Summary: Equatable, Sendable {
        public var text: String
        public var danger: Bool
    }

    /// The footer's line: the first that applies, in order of precedence. A pattern that isn't valid, or takes too
    /// long, is said under the Find field, once: the footer says what it says of any plan that renames nothing.
    /// `sidecars`: how many sidecars the pictures renamed take along ("6 will be renamed with 4 sidecars").
    public static func summary(
        plan: BatchRenamePlan, checking: Bool, checkError: String?, sidecars: Int = 0
    ) -> Summary {
        if let checkError, !checkError.isEmpty {
            return Summary(text: checkError, danger: true)
        }
        if let settingsError = plan.settingsError, !settingsError.isEmpty,
            settingsError != BatchRename.patternIsNotValid, settingsError != BatchRename.patternTakesTooLong
        {
            return Summary(text: settingsError, danger: true)
        }
        if checking {
            return Summary(text: "Checking names\u{2026}", danger: false)
        }
        if plan.blockingCount > 0 {
            let count = FormatLocale.count(plan.blockingCount)
            return Summary(
                text: "\(count) \(plan.blockingCount == 1 ? "name" : "names") to fix before renaming", danger: true)
        }
        if plan.renameCount == 0 {
            return Summary(text: "Nothing to rename yet", danger: false)
        }
        var renamed = "\(FormatLocale.count(plan.renameCount)) will be renamed"
        if sidecars > 0 { renamed += " with \(FormatLocale.count(sidecars)) \(sidecars == 1 ? "sidecar" : "sidecars")" }
        var parts = [renamed]
        let numbered = plan.items.filter {
            if case .rename(_, _, let added, _, _, _) = $0 { return added != nil }
            return false
        }.count
        if numbered > 0 { parts.append("\(FormatLocale.count(numbered)) get a number") }
        if plan.skippedCount > 0 { parts.append("\(FormatLocale.count(plan.skippedCount)) skipped") }
        // An item whose new name is the name it has: not skipped, there is nothing to do.
        if plan.unchangedCount > 0 {
            let has = plan.unchangedCount == 1 ? "already has that name" : "already have those names"
            parts.append("\(FormatLocale.count(plan.unchangedCount)) \(has)")
        }
        return Summary(text: parts.joined(separator: " \u{00B7} "), danger: false)
    }
}
