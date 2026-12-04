import FTTestSupport
import Foundation
import Testing

@testable import FTFoundation

private let now = "2026-10-04T11:32:10"

private func item(
    _ name: String, isFolder: Bool = false, path: String? = nil, createdAt: String? = "2026-09-30T10:12:40",
    modifiedAt: String? = "2026-10-01T08:30:15", takenAt: String? = nil
) -> BatchRenameItem {
    BatchRenameItem(
        path: path ?? "/trip/\(name)", name: name, isFolder: isFolder, createdAt: createdAt, modifiedAt: modifiedAt,
        takenAt: takenAt)
}

/// The new names, or nil for an item left as it is.
private func names(_ settings: BatchRenameSettings, _ itemNames: [String]) -> [String?] {
    BatchRename.proposeNames(settings: settings, items: itemNames.map { item($0) }, now: now).names.map { proposed in
        if case .renamed(let name, _, _, _) = proposed { name } else { nil }
    }
}

private func proposed(_ settings: BatchRenameSettings, _ items: [BatchRenameItem]) -> ProposedNames {
    BatchRename.proposeNames(settings: settings, items: items, now: now)
}

private func renamedName(_ name: ProposedName) -> String? {
    if case .renamed(let name, _, _, _) = name { name } else { nil }
}

private func plan(
    _ settings: BatchRenameSettings, _ itemNames: [String], folderNames: [String]? = nil,
    caseSensitive: Bool = false, cannotRename: [DiskPath: String] = [:]
) -> BatchRenamePlan {
    BatchRename.planBatchRename(
        BatchRenamePlanInput(
            settings: settings, items: itemNames.map { item($0) },
            folders: ["/trip": BatchRenameFolder(names: folderNames ?? itemNames, caseSensitive: caseSensitive)],
            cannotRename: cannotRename, now: now))
}

private func outcome(_ planItem: BatchRenamePlanItem) -> String {
    switch planItem {
    case .unchanged: "unchanged"
    case .rename(let name, _, _, _, _, _): name
    case .problem(let proposedName, _, let problem):
        switch problem {
        case .invalid: "invalid:\(proposedName)"
        case .taken: "taken:\(proposedName)"
        case .skippedTaken: "skippedTaken:\(proposedName)"
        case .cannotRename: "cannotRename:\(proposedName)"
        }
    }
}

private func segmentsOf(_ planItem: BatchRenamePlanItem) -> [NameSegment] {
    switch planItem {
    case .unchanged: []
    case .rename(_, let segments, _, _, _, _): segments
    case .problem(_, let segments, _): segments
    }
}

private func seg(_ text: String, _ changed: Bool) -> NameSegment { NameSegment(text: text, changed: changed) }

struct BatchRenameSplitTests {
    @Test func takesWhatFollowsTheLastDotAsTheExtension() {
        #expect(NumberedNames.splitItemName("photo.jpg", isFolder: false) == .init(stem: "photo", extension: "jpg"))
        #expect(
            NumberedNames.splitItemName("archive.tar.gz", isFolder: false)
                == .init(stem: "archive.tar", extension: "gz"))
        #expect(NumberedNames.splitItemName("Tool.app", isFolder: false) == .init(stem: "Tool", extension: "app"))
    }

    @Test func findsNoExtensionInAFolderADotfileANameEndingInADotOrWithoutOne() {
        #expect(
            NumberedNames.splitItemName("photos.2026", isFolder: true) == .init(stem: "photos.2026", extension: nil))
        #expect(NumberedNames.splitItemName(".env", isFolder: false) == .init(stem: ".env", extension: nil))
        #expect(NumberedNames.splitItemName("draft.", isFolder: false) == .init(stem: "draft.", extension: nil))
        #expect(NumberedNames.splitItemName("README", isFolder: false) == .init(stem: "README", extension: nil))
        #expect(
            NumberedNames.splitItemName(".config.json", isFolder: false) == .init(stem: ".config", extension: "json"))
    }
}

struct ReplaceTextTests {
    @Test func findsAccentedLettersHoweverTheyAreWritten() {
        let decomposed = "Cafe\u{301} menu.pdf"
        let cafe = BatchRenameSettings(find: "Caf\u{E9}", replaceWith: "Bistro")
        #expect(names(cafe, [decomposed]) == ["Bistro menu.pdf"])
        // Typed as "e" and an accent, it finds the name written with "é".
        let typedDecomposed = BatchRenameSettings(find: "Cafe\u{301}", replaceWith: "Bistro")
        #expect(names(typedDecomposed, ["Caf\u{E9}.pdf"]) == ["Bistro.pdf"])
        // No match: the name keeps the way its accents are written.
        #expect(names(BatchRenameSettings(find: "tea", replaceWith: "x"), [decomposed]) == [nil])
        // A change that only writes the accent another way is no change.
        #expect(names(BatchRenameSettings(find: "\u{E9}", replaceWith: "e\u{301}"), [decomposed]) == [nil])
    }

    @Test func replacesEveryMatchIgnoringCaseUnlessAskedNotTo() {
        #expect(
            names(BatchRenameSettings(find: "img_", replaceWith: "Lisbon "), ["IMG_2041.jpg"]) == ["Lisbon 2041.jpg"])
        #expect(
            names(BatchRenameSettings(find: "img_", replaceWith: "x", matchCase: true), ["IMG_2041.jpg"]) == [nil])
        #expect(names(BatchRenameSettings(find: "a", replaceWith: "o"), ["banana.txt"]) == ["bonono.txt"])
    }

    @Test func leavesAnItemWithoutAMatchAndEveryItemWithNothingToFind() {
        #expect(
            names(BatchRenameSettings(find: "copy", replaceWith: ""), ["a copy.txt", "b.txt"]) == ["a.txt", nil])
        #expect(names(BatchRenameSettings(find: "", replaceWith: "x"), ["a.txt"]) == [nil])
    }

    @Test func takesPlainTextAsTypedDotsDollarsAndBracketsAreJustCharacters() {
        #expect(names(BatchRenameSettings(find: ".", replaceWith: "$1"), ["a.b.c.txt"]) == ["a$1b$1c.txt"])
        #expect(
            names(BatchRenameSettings(find: "(1)", replaceWith: "[one]"), ["report (1).pdf"]) == ["report [one].pdf"])
    }

    @Test func worksInANameAnExtensionOrBothAsApplyToSays() {
        #expect(
            names(BatchRenameSettings(find: "jpg", replaceWith: "png"), ["jpg photo.jpg"]) == ["png photo.jpg"])
        #expect(
            names(
                BatchRenameSettings(find: "jpeg", replaceWith: "jpg", applyTo: .extensionPart),
                ["jpeg.jpeg", "a.png"]) == ["jpeg.jpg", nil])
        #expect(
            names(BatchRenameSettings(find: ".", replaceWith: "_", applyTo: .both), ["a.b.txt"]) == ["a_b_txt"])
        // An extension replaced with nothing takes its dot with it.
        #expect(
            names(
                BatchRenameSettings(find: "bak", replaceWith: "", applyTo: .extensionPart),
                ["notes.bak", "x.bak"]) == ["notes", "x"])
    }

    @Test func usesARegularExpressionsGroupsInTheReplacement() {
        func regex(_ find: String, _ replaceWith: String) -> BatchRenameSettings {
            BatchRenameSettings(find: find, replaceWith: replaceWith, useRegex: true)
        }
        #expect(names(regex("^IMG_(\\d+)$", "Lisbon $1"), ["IMG_2041.HEIC"]) == ["Lisbon 2041.HEIC"])
        #expect(
            names(regex("(\\d{4})-(\\d{2})-(\\d{2})", "$3.$2.$1"), ["2026-10-04 notes.txt"])
                == ["04.10.2026 notes.txt"])
        #expect(
            names(regex("(?<word>\\w+)_(?<n>\\d+)", "$<n> $<word>"), ["lisbon_12.jpg"]) == ["12 lisbon.jpg"])
        #expect(names(regex("\\d+", "[$&]"), ["a1b22.txt"]) == ["a[1]b[22].txt"])
        #expect(names(regex("^", "2026 "), ["notes.txt"]) == ["2026 notes.txt"])
    }

    @Test func matchesCaseOnlyWhenAskedWithARegularExpressionToo() {
        #expect(
            names(BatchRenameSettings(find: "^a", replaceWith: "x", useRegex: true), ["Apple.txt"]) == ["xpple.txt"])
        #expect(
            names(
                BatchRenameSettings(find: "^a", replaceWith: "x", matchCase: true, useRegex: true), ["Apple.txt"])
                == [nil])
    }

    // The rules are NSRegularExpression's: a letter of any script is a word character, a group can be named and
    // referred to, and ignoring case can be asked for in the pattern itself.
    @Test func readsARegularExpressionAsTheSystemDoes() {
        func regex(_ find: String, _ replaceWith: String, matchCase: Bool = false) -> BatchRenameSettings {
            BatchRenameSettings(find: find, replaceWith: replaceWith, matchCase: matchCase, useRegex: true)
        }
        #expect(names(regex("\\w+", "x"), ["caf\u{E9} \u{65E5}\u{672C}.txt"]) == ["x x.txt"])
        #expect(names(regex("\\d+", "#"), ["page \u{663}.txt"]) == ["page #.txt"])
        #expect(names(regex("\\bcaf\u{E9}\\b", "bar"), ["caf\u{E9} menu.txt"]) == ["bar menu.txt"])
        #expect(names(regex("(?<c>.)\\k<c>", "$<c>"), ["aabbc.txt"]) == ["abc.txt"])
        #expect(names(regex("(?i)img", "Photo", matchCase: true), ["IMG_1.jpg"]) == ["Photo_1.jpg"])
        #expect(names(regex("\\Qa.b\\E", "x"), ["a.b a-b.txt"]) == ["x a-b.txt"])
        #expect(names(regex("ss", "#"), ["Stra\u{DF}e.txt"]) == ["Stra#e.txt"])
        #expect(names(regex("s$", ""), ["notes.txt"]) == ["note.txt"])
    }

    // Text that isn't a regular expression is found as typed, each letter in either case and nothing longer.
    @Test func findsPlainTextLetterByLetterWhenIgnoringCase() {
        let settings = BatchRenameSettings(find: "ss", replaceWith: "#")
        #expect(names(settings, ["Stra\u{DF}e.txt", "MESSE.txt"]) == [nil, "ME#E.txt"])
    }

    @Test func saysWhenAPatternIsBrokenAndChangesNothing() {
        let result = proposed(
            BatchRenameSettings(find: "(unclosed", replaceWith: "x", useRegex: true), [item("a.txt")])
        #expect(result.settingsError == "The pattern isn\u{2019}t valid.")
        #expect(result.names == [.unchanged])
    }

    @Test func marksTheReplacedPartsForThePreview() {
        let result = proposed(BatchRenameSettings(find: "IMG_", replaceWith: "Lisbon "), [item("IMG_2041.jpg")])
        #expect(
            result.names[0]
                == .renamed(
                    name: "Lisbon 2041.jpg", segments: [seg("Lisbon ", true), seg("2041.jpg", false)],
                    usedCreatedForTaken: false, emptyName: false))
    }
}

struct PatternTimeLimitTests {
    // A pattern that backtracks without end would keep the Rename sheet from answering for minutes: it gets a moment
    // per name, then nothing is renamed by it and the sheet says why.
    @Test func givesUpOnAPatternThatTakesTooLongAndSaysSo() {
        let settings = BatchRenameSettings(find: "(a+)+$", replaceWith: "x", useRegex: true)
        let stubborn = String(repeating: "a", count: 40) + "!.txt"
        let started = Date()
        let result = proposed(settings, [item("plain.txt"), item(stubborn), item("aaa"), item("baa")])
        #expect(Date().timeIntervalSince(started) < 5)
        #expect(result.settingsError == BatchRename.patternTakesTooLong)
        #expect(result.names == [.unchanged, .unchanged, .unchanged, .unchanged])
        let made = plan(settings, ["plain.txt", stubborn])
        #expect(made.settingsError == BatchRename.patternTakesTooLong)
        #expect(made.renameCount == 0)
    }

    // Names that each stay inside the limit for one name add up: a thousand of them would keep the sheet for
    // seconds at every key typed. Together they get a quarter of a second and a little for each character, then
    // nothing is renamed and the sheet says why.
    @Test func givesUpOnAPatternThatTakesTooLongOverAllTheNamesTogether() {
        let settings = BatchRenameSettings(find: "(a+)+$", replaceWith: "x", useRegex: true)
        let slow = (0..<1_000).map { item(String(repeating: "a", count: 16) + "!\($0).txt") }
        // One such name alone is well inside its 50 ms.
        #expect(proposed(settings, [slow[0]]).settingsError == nil)
        let (result, seconds) = CPUTime.measureThread { proposed(settings, slow) }
        #expect(result.settingsError == BatchRename.patternTakesTooLong)
        #expect(result.names.allSatisfy { $0 == .unchanged })
        #expect(seconds < 1)
    }

    // Fifty thousand ordinary names under ordinary patterns come nowhere near that limit.
    @Test func leavesOrdinaryPatternsAloneOverFiftyThousandNames() {
        let photos = (0..<50_000).map { item("IMG_\(1000 + $0).HEIC") }
        let numbered = proposed(
            BatchRenameSettings(find: "^IMG_(\\d+)$", replaceWith: "Lisbon $1", useRegex: true), photos)
        #expect(numbered.settingsError == nil)
        #expect(renamedName(numbered.names[49_999]) == "Lisbon 50999.HEIC")
        let notes = (0..<50_000).map { item("2026-10-04 notes \($0).txt") }
        let dated = proposed(
            BatchRenameSettings(find: "(\\d{4})-(\\d{2})-(\\d{2})", replaceWith: "$3.$2.$1", useRegex: true), notes)
        #expect(dated.settingsError == nil)
        #expect(renamedName(dated.names[49_999]) == "04.10.2026 notes 49999.txt")
    }

    // The same pattern on names it is quickly through with renames them as ever.
    @Test func leavesAPatternThatIsQuickAlone() {
        let settings = BatchRenameSettings(find: "(a+)+$", replaceWith: "x", useRegex: true)
        #expect(names(settings, ["baa", "b.txt"]) == ["bx", nil])
        #expect(proposed(settings, [item("baa")]).settingsError == nil)
    }
}

struct ExpandReplacementTests {
    private func match(_ pattern: String, _ subject: String) throws -> RenameMatch {
        try #require(try RenamePattern(regex: pattern, ignoreCase: false).matches(in: subject).first)
    }

    private func expand(_ template: String, _ found: RenameMatch, _ subject: String) -> String {
        BatchRename.expandReplacement(template, match: found, subject: subject)
    }

    @Test func expandsGroupsTheMatchAndWhatIsAroundIt() throws {
        let found = try match("(b)(c)", "abcd")
        #expect(expand("$2$1", found, "abcd") == "cb")
        #expect(expand("[$&]", found, "abcd") == "[bc]")
        #expect(expand("$`|$'", found, "abcd") == "a|d")
        #expect(expand("$$1", found, "abcd") == "$1")
    }

    @Test func keepsWhatNamesNoGroupAsTyped() throws {
        let found = try match("(b)", "abc")
        #expect(expand("$3", found, "abc") == "$3")
        #expect(expand("$<x>", found, "abc") == "$<x>")
        #expect(expand("cost $", found, "abc") == "cost $")
        #expect(expand("$x", found, "abc") == "$x")
    }

    @Test func putsNothingForAGroupThatMatchedNothingOrANameThatIsntAGroup() throws {
        let either = try match("(a)|(b)", "b")
        #expect(expand("[$1][$2]", either, "b") == "[][b]")
        let named = try match("(?<word>\\w+)", "hi")
        #expect(expand("$<other>|$<word>", named, "hi") == "|hi")
        #expect(expand("$<word", named, "hi") == "$<word")
    }

    @Test func readsTwoDigitsOnlyWhenThereAreThatManyGroups() throws {
        let eleven = try match("(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)(k)", "abcdefghijk")
        #expect(expand("$11", eleven, "abcdefghijk") == "k")
        let one = try match("(a)", "a")
        #expect(expand("$10", one, "a") == "a0")
    }
}

struct AddTextTests {
    @Test func addsBeforeOrAfterTheNameOrTheExtension() {
        #expect(names(BatchRenameSettings(mode: .add, addText: " (edited)"), ["a.txt"]) == ["a (edited).txt"])
        #expect(
            names(BatchRenameSettings(mode: .add, addText: "old-", addWhere: .before), ["a.txt"]) == ["old-a.txt"])
        #expect(
            names(BatchRenameSettings(mode: .add, addText: ".bak", applyTo: .both), ["a.txt"]) == ["a.txt.bak"])
        #expect(
            names(
                BatchRenameSettings(mode: .add, addText: "x", applyTo: .extensionPart), ["a.txt", "README"])
                == ["a.txtx", nil])
    }

    @Test func dropsSpacesItWouldLeaveAtEitherEndAndChangesNothingWithNoText() {
        #expect(
            names(BatchRenameSettings(mode: .add, addText: " draft", addWhere: .before), ["a.txt"]) == ["drafta.txt"])
        #expect(names(BatchRenameSettings(mode: .add, addText: "   "), ["a.txt"]) == [nil])
        #expect(names(BatchRenameSettings(mode: .add, addText: ""), ["a.txt"]) == [nil])
    }

    @Test func treatsAFoldersWholeNameAsItsName() {
        let result = proposed(BatchRenameSettings(mode: .add, addText: " old"), [item("photos.2026", isFolder: true)])
        #expect(renamedName(result.names[0]) == "photos.2026 old")
    }
}

struct ChangeCaseTests {
    private func caseSettings(_ style: BatchRenameCase, _ applyTo: BatchRenameApplyTo = .name) -> BatchRenameSettings {
        BatchRenameSettings(mode: .changeCase, caseStyle: style, applyTo: applyTo)
    }

    @Test func changesTheCaseOfTheNameTheExtensionOrBoth() {
        #expect(names(caseSettings(.lower), ["My Photo.JPG"]) == ["my photo.JPG"])
        #expect(names(caseSettings(.upper, .both), ["a.txt"]) == ["A.TXT"])
        #expect(names(caseSettings(.lower, .extensionPart), ["A.JPG"]) == ["A.jpg"])
    }

    @Test func leavesNamesAlreadyInThatCase() {
        #expect(names(caseSettings(.lower), ["done.txt"]) == [nil])
    }

    @Test func raisesTheFirstLetterOfEachWordForTitleCaseAndLeavesTheRest() {
        #expect(BatchRename.changeCase("readMe file", .title) == "ReadMe File")
        #expect(BatchRename.changeCase("my-project_notes (draft)", .title) == "My-Project_Notes (Draft)")
        #expect(BatchRename.changeCase("\u{E9}lan vital", .title) == "\u{C9}lan Vital")
        #expect(BatchRename.changeCase("2026 trip", .title) == "2026 Trip")
        // A word after a dot is a word: the extension, too, when Apply To takes it in.
        #expect(names(caseSettings(.title, .both), ["my photo.jpg"]) == ["My Photo.Jpg"])
        #expect(names(caseSettings(.title), ["archive.tar.gz"]) == ["Archive.Tar.gz"])
    }
}

struct FormatTests {
    private func format(
        nameFormat: BatchRenameNameFormat = .index, formatWhere: BatchRenameWhere = .after,
        customName: String = "File", keepNames: Bool = false, startAt: Int = 1, step: Int = 1,
        digits: BatchRenameDigits = .fixed(5), separator: BatchRenameSeparator = .space,
        dateSource: BatchRenameDateSource = .created, dateFormat: BatchRenameDateFormat = .ymd,
        dateSeparator: BatchRenameDateSeparator = .hyphen, customDatePattern: String = "YYYY-MM-DD at HH.mm",
        applyTo: BatchRenameApplyTo = .name
    ) -> BatchRenameSettings {
        BatchRenameSettings(
            mode: .format, nameFormat: nameFormat, formatWhere: formatWhere, customName: customName,
            keepNames: keepNames, startAt: startAt, step: step, digits: digits, separator: separator,
            dateSource: dateSource, dateFormat: dateFormat, dateSeparator: dateSeparator,
            customDatePattern: customDatePattern, applyTo: applyTo)
    }

    @Test func numbersItemsAsFinderDoes() {
        #expect(names(format(), ["a.jpg", "b.png", "c"]) == ["File 1.jpg", "File 2.png", "File 3"])
    }

    @Test func startsStepsAndPutsTheNumberBeforeTheNameWhenAsked() {
        #expect(
            names(format(formatWhere: .before, customName: "Trip", startAt: 10, step: 5), ["a.jpg", "b.jpg"])
                == ["10 Trip.jpg", "15 Trip.jpg"])
    }

    @Test func padsACounterToItsDigitsOrToTheLastNumbers() {
        #expect(names(format(nameFormat: .counter), ["a", "b"]) == ["File 00001", "File 00002"])
        #expect(names(format(nameFormat: .counter, digits: .fixed(2)), ["a"]) == ["File 01"])
        let twelve = (0..<12).map { "f\($0)" }
        #expect(names(format(nameFormat: .counter, digits: .auto), twelve)[0] == "File 01")
        #expect(names(format(nameFormat: .counter, digits: .auto), ["a", "b"])[1] == "File 2")
    }

    @Test func joinsWithTheSeparatorChosenOrNone() {
        #expect(names(format(separator: .underscore), ["a.jpg"]) == ["File_1.jpg"])
        #expect(names(format(separator: .none), ["a.jpg"]) == ["File1.jpg"])
        #expect(names(format(formatWhere: .before, separator: .hyphen), ["a.jpg"]) == ["1-File.jpg"])
    }

    @Test func keepsEachItemsOwnNameAndAddsTheNumberToIt() {
        #expect(
            names(format(keepNames: true), ["IMG_2041.jpg", "notes.txt"]) == ["IMG_2041 1.jpg", "notes 2.txt"])
    }

    @Test func putsInTheDateChosenInTheFormatChosen() {
        let photo = item("IMG_2041.HEIC", takenAt: "2026-05-14T18:02:11")
        func date(_ settings: BatchRenameSettings) -> String? {
            renamedName(proposed(settings, [photo]).names[0])
        }
        func dated(
            _ source: BatchRenameDateSource = .created, _ dateFormat: BatchRenameDateFormat = .ymd,
            _ dateSeparator: BatchRenameDateSeparator = .hyphen
        ) -> BatchRenameSettings {
            format(
                nameFormat: .date, customName: "Lisbon", dateSource: source, dateFormat: dateFormat,
                dateSeparator: dateSeparator)
        }
        #expect(date(dated()) == "Lisbon 2026-09-30.HEIC")
        #expect(date(dated(.modified)) == "Lisbon 2026-10-01.HEIC")
        #expect(date(dated(.taken)) == "Lisbon 2026-05-14.HEIC")
        #expect(date(dated(.today)) == "Lisbon 2026-10-04.HEIC")
        #expect(date(dated(.taken, .ymdHMS, .none)) == "Lisbon 20260514180211.HEIC")
        #expect(date(dated(.taken, .dmyy, .underscore)) == "Lisbon 14_05_26.HEIC")
    }

    @Test func usesTheDateCreatedForAnItemWithNoDateTakenAndSaysSo() {
        let result = proposed(format(nameFormat: .date, dateSource: .taken), [item("notes.txt")])
        guard case .renamed(let name, _, let usedCreated, _) = result.names[0] else {
            Issue.record("not renamed")
            return
        }
        #expect(name == "File 2026-09-30.txt")
        #expect(usedCreated)
    }

    @Test func followsACustomDatePatternKeepingWhatIsntAToken() {
        let settings = format(
            nameFormat: .date, dateSource: .modified, dateFormat: .custom, customDatePattern: "YYYY-DD-MM at HH.mm.ss")
        #expect(names(settings, ["a.jpg"]) == ["File 2026-01-10 at 08.30.15.jpg"])
    }

    @Test func keepsTextInSquareBracketsAsTypedEvenLettersThatAreTokens() {
        func pattern(_ customDatePattern: String) -> [String?] {
            names(
                format(
                    nameFormat: .date, dateSource: .modified, dateFormat: .custom,
                    customDatePattern: customDatePattern), ["a.jpg"])
        }
        #expect(pattern("[Mission] YYYY") == ["File Mission 2026.jpg"])
        #expect(pattern("Mission YYYY") == ["File Mi15ion 2026.jpg"])
        // An unclosed bracket is only a bracket.
        #expect(pattern("[YYYY") == ["File [2026.jpg"])
        // Bracketed tokens don't count as the token the pattern needs.
        let bracketed = proposed(
            format(nameFormat: .date, dateFormat: .custom, customDatePattern: "[YYYY]"), [item("a.jpg")])
        #expect(bracketed.settingsError?.contains("at least one of YYYY") == true)
    }

    @Test func asksForATokenInACustomDatePatternThatHasNone() {
        func error(_ pattern: String) -> String? {
            proposed(format(nameFormat: .date, dateFormat: .custom, customDatePattern: pattern), [item("a.jpg")])
                .settingsError
        }
        #expect(error("today")?.contains("at least one of YYYY") == true)
        // The same check twice: nothing carries over between checks.
        #expect(error("YYYY") == nil)
        #expect(error("YYYY") == nil)
    }

    @Test func leavesAnItemWithoutTheDateAskedForAsItIs() {
        let result = proposed(
            format(nameFormat: .date, dateSource: .modified), [item("a.jpg", modifiedAt: nil)])
        #expect(result.names == [.unchanged])
    }

    @Test func ignoresApplyToTheExtensionIsAlwaysKept() {
        #expect(names(format(applyTo: .both), ["a.jpg"]) == ["File 1.jpg"])
    }
}

struct DatesAndNumbersTests {
    @Test func writesEveryOfferedFormatWithEverySeparator() {
        let date = "2026-05-04T08:09:07"
        func formatted(_ format: BatchRenameDateFormat, _ separator: BatchRenameDateSeparator = .hyphen) -> String {
            BatchRename.formatDate(date, BatchRenameSettings(dateFormat: format, dateSeparator: separator))
        }
        #expect(formatted(.ymd) == "2026-05-04")
        #expect(formatted(.ymdHM, .dot) == "2026.05.04.08.09")
        #expect(formatted(.ymdHMS, .space) == "2026 05 04 08 09 07")
        #expect(formatted(.dmy, .underscore) == "04_05_2026")
        #expect(formatted(.dmyy, .none) == "040526")
        #expect(formatted(.mdy) == "05-04-2026")
        #expect(formatted(.yymd) == "26-05-04")
        #expect(formatted(.ym) == "2026-05")
        #expect(BatchRename.formatDate("2009-01-02T00:00:00", BatchRenameSettings(dateFormat: .dmyy)) == "02-01-09")
    }

    @Test func describesAFormatWithItsSeparator() {
        #expect(BatchRename.describeDateFormat(.ymd, separator: .hyphen) == "YYYY-MM-DD")
        #expect(BatchRename.describeDateFormat(.dmyy, separator: .none) == "DDMMYY")
        #expect(BatchRename.describeDateFormat(.ymdHM, separator: .space) == "YYYY MM DD HH mm")
    }

    @Test func numbersByStartAndStep() {
        #expect(BatchRename.formatNumber(BatchRenameSettings(startAt: 0, step: 10), index: 3, count: 4) == "30")
        #expect(
            BatchRename.formatNumber(
                BatchRenameSettings(nameFormat: .counter, digits: .fixed(3)), index: 0, count: 1) == "001")
        #expect(
            BatchRename.formatNumber(
                BatchRenameSettings(nameFormat: .counter, digits: .fixed(2)), index: 199, count: 200) == "200")
    }

    @Test func readsADateItCantMakeSenseOfAsAllZerosRatherThanFailing() {
        #expect(BatchRename.formatDate("not a date", BatchRenameSettings(dateFormat: .ymd)) == "0000-00-00")
    }

    @Test func readsAMomentOnThisMacsClock() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let date = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 5, day: 14, hour: 18, minute: 2, second: 11)))
        #expect(BatchRename.toLocalDateTime(date) == "2026-05-14T18:02:11")
    }
}

struct SavedSettingsTests {
    @Test func keepsWhatIsValidAndPutsTheDefaultInPlaceOfAnythingElse() {
        #expect(BatchRename.sanitizeSettings(nil) == BatchRenameSettings.defaults)
        let read = BatchRename.sanitizeSettings(
            .object([
                "mode": .string("format"), "nameFormat": .string("date"), "dateSource": .string("taken"),
                "dateFormat": .string("dmyy"), "dateSeparator": .string(""), "separator": .string("_"),
                "digits": .number(3), "startAt": .number(7.6), "step": .number(-2), "find": .number(42),
                "useRegex": .string("yes"), "onConflict": .string("skip"), "applyTo": .string("sideways"),
            ]))
        #expect(read.mode == .format)
        #expect(read.nameFormat == .date)
        #expect(read.dateSource == .taken)
        #expect(read.dateFormat == .dmyy)
        #expect(read.dateSeparator == .none)
        #expect(read.separator == .underscore)
        #expect(read.digits == .fixed(3))
        #expect(read.startAt == 8)
        #expect(read.step == 1)
        #expect(read.find == "")
        #expect(!read.useRegex)
        #expect(read.onConflict == .skip)
        #expect(read.applyTo == .name)
    }

    @Test func takesTheDefaultForNumbersThatArentNumbersAndKeepsLongTextShort() {
        let read = BatchRename.sanitizeSettings(
            .object([
                "startAt": .number(.infinity), "step": .string("3"),
                "customName": .string(String(repeating: "x", count: 400)), "matchCase": .string("true"),
                "keepNames": .number(1), "mode": .null,
            ]))
        #expect(read.startAt == BatchRenameSettings.defaults.startAt)
        #expect(read.step == BatchRenameSettings.defaults.step)
        #expect(!read.matchCase)
        #expect(!read.keepNames)
        #expect(read.mode == .replace)
        #expect(read.customName.count == 255)
        #expect(BatchRename.sanitizeSettings(.object(["startAt": .number(2e12)])).startAt == 999_999_999)
    }

    // A preset's name and its texts are cut at their limits between characters: an emoji across the limit goes whole.
    @Test func cutsAPresetsNameAndTextsBetweenCharacters() {
        let name = String(repeating: "n", count: 79) + "\u{1F600}"
        let text = String(repeating: "t", count: 254) + "\u{1F600}"
        let presets = BatchRename.sanitizePresets(
            .array([.object(["name": .string(name), "settings": .object(["customName": .string(text)])])]))
        #expect(presets.first?.name == String(repeating: "n", count: 79))
        #expect(presets.first?.settings.customName == String(repeating: "t", count: 254))
    }

    // A preset is read with its pattern as it was typed, and renames with it.
    @Test func readsAPresetWithARegularExpressionThatStillRenames() throws {
        let presets = BatchRename.sanitizePresets(
            .array([
                .object([
                    "name": .string("Lisbon"),
                    "settings": .object([
                        "find": .string("^IMG_(?<n>\\d+)$"), "replaceWith": .string("Lisbon $<n> ($1)"),
                        "useRegex": .bool(true), "matchCase": .bool(true),
                    ]),
                ])
            ]))
        let settings = try #require(presets.first?.settings)
        #expect(settings.useRegex)
        #expect(names(settings, ["IMG_2041.HEIC", "img_7.jpg"]) == ["Lisbon 2041 (2041).HEIC", nil])
    }

    @Test func dropsPresetsWithoutANameOrWithOneAlreadyUsedAndKeepsAtMostTheLimit() {
        let presets = BatchRename.sanitizePresets(
            .array([
                .object(["name": .string(" Photos "), "settings": .object(["mode": .string("format")])]),
                .object(["name": .string("photos"), "settings": .object([:])]),
                .object(["name": .string(""), "settings": .object([:])]),
                .null,
                .object(["settings": .object([:])]),
            ]))
        #expect(presets == [BatchRenamePreset(name: "Photos", settings: BatchRenameSettings(mode: .format))])
        #expect(BatchRename.sanitizePresets(.string("x")) == [])
        let many = (0..<(BatchRename.maxPresets + 5)).map { index in
            JSONNode.object(["name": .string("p\(index)"), "settings": .object([:])])
        }
        #expect(BatchRename.sanitizePresets(.array(many)).count == BatchRename.maxPresets)
    }

    /// The settings a new install starts with, as the state file holds them.
    static let defaultSettings: JSONNode = .object([
        "mode": .string("replace"), "find": .string(""), "replaceWith": .string(""), "matchCase": .bool(false),
        "useRegex": .bool(false), "addText": .string(""), "addWhere": .string("after"),
        "nameFormat": .string("index"), "formatWhere": .string("after"), "customName": .string("File"),
        "keepNames": .bool(false), "startAt": .number(1), "step": .number(1), "digits": .number(5),
        "separator": .string(" "), "dateSource": .string("created"), "dateFormat": .string("ymd"),
        "dateSeparator": .string("-"), "customDatePattern": .string("YYYY-MM-DD at HH.mm"),
        "caseStyle": .string("lower"), "applyTo": .string("name"), "onConflict": .string("number"),
    ])

    /// The settings and presets read from `record`, as the state writes them back.
    static func written(_ record: [String: JSONNode]) -> (settings: JSONNode, presets: JSONNode) {
        let read = PreferencesSanitizer.sanitize(.object(record), defaults: .defaults())
        return (read.node(.batchRenameSettings), read.node(.batchRenamePresets))
    }

    @Test func theStandardSanitizersWriteWhatTheStateHolds() throws {
        #expect(Self.written([:]).settings == Self.defaultSettings)
        #expect(Self.written(["batchRenameSettings": .string("x")]).settings == Self.defaultSettings)
        #expect(Self.written(["batchRenamePresets": .object([:])]).presets == .array([]))
        let kept = Self.written([
            "batchRenamePresets": .array([
                .object(["name": .string("A"), "settings": .object(["digits": .string("auto")])])
            ])
        ]).presets
        let preset = try #require(kept.array?.first?.object)
        #expect(preset["name"] == .string("A"))
        #expect(preset["settings"]?["digits"] == .string("auto"))
        #expect(preset["settings"]?["startAt"] == .number(1))
    }
}

struct PlanTests {
    @Test func renamesWhatChangesAndCountsWhatDoesnt() {
        let result = plan(BatchRenameSettings(find: "IMG_", replaceWith: "Lisbon "), ["IMG_1.jpg", "notes.txt"])
        #expect(result.items.map(outcome) == ["Lisbon 1.jpg", "unchanged"])
        #expect(
            (result.renameCount, result.unchangedCount, result.skippedCount, result.blockingCount) == (1, 1, 0, 0))
    }

    @Test func numbersANameTakenBySomethingElseInTheFolderAndTheNextFreeNumber() {
        let result = plan(
            BatchRenameSettings(find: "IMG_", replaceWith: "Lisbon "), ["IMG_1.jpg"],
            folderNames: ["IMG_1.jpg", "Lisbon 1.jpg", "Lisbon 1 2.jpg", ".hidden"])
        #expect(result.items.map(outcome) == ["Lisbon 1 3.jpg"])
        guard case .rename(_, let segments, let added, _, _, _) = result.items[0] else {
            Issue.record("not renamed")
            return
        }
        #expect(added == 3)
        #expect(segments == [seg("Lisbon ", true), seg("1", false), seg(" 3", true), seg(".jpg", false)])
    }

    @Test func numbersRepeatsInsideTheBatchInOrderWithFormatsSeparator() {
        let result = plan(
            BatchRenameSettings(mode: .format, nameFormat: .date, customName: "Trip", separator: .underscore),
            ["a.jpg", "b.jpg", "c.png"])
        #expect(result.items.map(outcome) == ["Trip_2026-09-30.jpg", "Trip_2026-09-30_2.jpg", "Trip_2026-09-30.png"])
    }

    @Test func numbersThousandsOfItemsWantingOneNameWithoutLookingFromTwoForEach() {
        let itemNames = (0..<20_000).map { "IMG_\($0).jpg" }
        // A taken number in the middle is still passed over.
        let (result, seconds) = CPUTime.measureThread {
            plan(
                BatchRenameSettings(find: "IMG_\\d+", replaceWith: "Lisbon", useRegex: true), itemNames,
                folderNames: itemNames + ["Lisbon 500.jpg"])
        }
        #expect(seconds < 10, "took \(seconds) s of CPU time")
        let given = result.items.map(outcome)
        #expect(Array(given.prefix(3)) == ["Lisbon.jpg", "Lisbon 2.jpg", "Lisbon 3.jpg"])
        #expect(given[498] == "Lisbon 499.jpg")
        #expect(given[499] == "Lisbon 501.jpg")
        #expect(Set(given).count == 20_000)
    }

    @Test func countsNamesAsTheDiskDoesCaseAndAccentsUnlessTheDiskTellsCaseApart() {
        let removeX = BatchRenameSettings(find: "x", replaceWith: "")
        #expect(plan(removeX, ["Ax.txt"], folderNames: ["Ax.txt", "a.TXT"]).items.map(outcome) == ["A 2.txt"])
        #expect(
            plan(removeX, ["Ax.txt"], folderNames: ["Ax.txt", "a.TXT"], caseSensitive: true).items.map(outcome)
                == ["A.txt"])
        // "é" typed as one character, and as "e" with an accent after it.
        #expect(
            plan(removeX, ["cafx\u{E9}.txt"], folderNames: ["cafx\u{E9}.txt", "cafe\u{301}.txt"]).items.map(outcome)
                == ["caf\u{E9} 2.txt"])
        #expect(
            BatchRename.nameKey("Cafe\u{301}", caseSensitive: false)
                == BatchRename.nameKey("caf\u{E9}", caseSensitive: false))
    }

    @Test func letsItemsSwapNamesAndChangeOnlyTheCaseOfTheirOwn() {
        // On a disk that minds case, "A" is free for "a" while "A.TXT" stays as it is.
        let minded = plan(
            BatchRenameSettings(mode: .changeCase, caseStyle: .upper, applyTo: .both), ["a", "A.TXT"],
            caseSensitive: true)
        #expect(minded.items.map(outcome) == ["A", "unchanged"])
        let ownCase = plan(BatchRenameSettings(mode: .changeCase, caseStyle: .upper), ["photo.jpg"])
        #expect(ownCase.items.map(outcome) == ["PHOTO.jpg"])
        // File 1 and File 2 numbered the other way round: each takes the other's name.
        let reorder = BatchRename.planBatchRename(
            BatchRenamePlanInput(
                settings: BatchRenameSettings(mode: .format), items: [item("File 2"), item("File 1")],
                folders: ["/trip": BatchRenameFolder(names: ["File 1", "File 2"], caseSensitive: false)], now: now))
        #expect(reorder.items.map(outcome) == ["File 1", "File 2"])
    }

    @Test func leavesAClashingItemAsItIsWithSkipAndSettlesTheRestAroundItsName() {
        // "b" can't take "c" (taken outside the batch), so it stays "b"; "a" wanted "b" and now finds it taken too.
        let both = plan(
            BatchRenameSettings(find: "^(a|b)$", replaceWith: "$1x", useRegex: true, onConflict: .skip), ["a", "b"],
            folderNames: ["a", "b", "ax", "bx"])
        #expect(both.items.map(outcome) == ["skippedTaken:ax", "skippedTaken:bx"])
        let chainSettings = BatchRenameSettings(find: "^(.)$", replaceWith: "$1$1", useRegex: true, onConflict: .skip)
        let chain = plan(chainSettings, ["a", "b"], folderNames: ["a", "b", "bb"])
        #expect(chain.items.map(outcome) == ["aa", "skippedTaken:bb"])
        #expect((chain.renameCount, chain.skippedCount, chain.blockingCount) == (1, 1, 0))
        // "File 1" can't become "File 2" (another item outside the batch has it), so it stays "File 1", and the first
        // item, which was to become "File 1", is skipped too.
        let cascade = plan(
            BatchRenameSettings(mode: .format, onConflict: .skip), ["x.txt", "File 1.txt"],
            folderNames: ["x.txt", "File 1.txt", "File 2.txt"])
        #expect(cascade.items.map(outcome) == ["skippedTaken:File 1.txt", "skippedTaken:File 2.txt"])
        // "File 1.txt" keeps its name, so it is in the folder: no other item is getting it.
        #expect(
            cascade.items[0]
                == .problem(
                    proposedName: "File 1.txt", segments: segmentsOf(cascade.items[0]),
                    problem: .skippedTaken(byItemInBatch: false)))
        #expect((cascade.renameCount, cascade.skippedCount) == (0, 2))
    }

    @Test func skipsAWholeBatchWhoseNamesEachWaitOnTheNextOnesAtOnce() {
        // "File 1" … "File 10000" numbered from 2: the last can't take the unselected "File 10001", so it keeps its
        // name, which the one before it wanted, and so on back.
        let folderNames = (0..<10_001).map { "File \($0 + 1).txt" }
        let (result, seconds) = CPUTime.measureThread {
            plan(
                BatchRenameSettings(mode: .format, startAt: 2, onConflict: .skip), Array(folderNames.prefix(10_000)),
                folderNames: folderNames)
        }
        #expect(seconds < 10, "took \(seconds) s of CPU time")
        #expect(result.renameCount == 0)
        #expect(result.skippedCount == 10_000)
        guard case .problem(let proposedName, _, let problem) = result.items[0] else {
            Issue.record("not a problem")
            return
        }
        #expect(proposedName == "File 2.txt")
        #expect(problem == .skippedTaken(byItemInBatch: false))
    }

    @Test func settlesClashesAsSettlingTheFolderAgainUntilNothingMoreIsSkippedWould() {
        var rng = SeededRandom(seed: 8_053)
        for _ in 0..<3_000 {
            let input = ClashCase.random(&rng)
            let label = "\(input.settings) \(input.items.map(\.name)) \(input.folders) \(input.cannotRename.keys)"
            #expect(
                BatchRename.planBatchRename(input).items.map(ClashCase.outcomeWithClash) == ClashCase.settle(input),
                Comment(rawValue: label))
        }
    }

    @Test func holdsTheRenameWithDontRenameUntilTheClashIsFixed() {
        let result = plan(
            BatchRenameSettings(find: "IMG_", replaceWith: "Lisbon ", onConflict: .block), ["IMG_1.jpg", "IMG_2.jpg"],
            folderNames: ["IMG_1.jpg", "IMG_2.jpg", "Lisbon 1.jpg"])
        #expect(result.items.map(outcome) == ["taken:Lisbon 1.jpg", "Lisbon 2.jpg"])
        guard case .problem(_, _, let problem) = result.items[0] else {
            Issue.record("not a problem")
            return
        }
        #expect(problem == .taken(byItemInBatch: false))
        #expect(result.blockingCount == 1)
        let inBatch = plan(
            BatchRenameSettings(mode: .format, nameFormat: .date, onConflict: .block), ["a.jpg", "b.jpg"])
        #expect(inBatch.items.map(outcome) == ["File 2026-09-30.jpg", "taken:File 2026-09-30.jpg"])
        guard case .problem(_, _, let second) = inBatch.items[1] else {
            Issue.record("not a problem")
            return
        }
        #expect(second == .taken(byItemInBatch: true))
    }

    @Test func neverRenamesToAnInvalidNameWhateverTheSetting() {
        let slash = plan(BatchRenameSettings(find: "-", replaceWith: "/"), ["a-b.txt"])
        #expect(slash.items.map(outcome) == ["invalid:a/b.txt"])
        #expect(slash.blockingCount == 1)
        let long = plan(BatchRenameSettings(mode: .add, addText: String(repeating: "x", count: 260)), ["a.txt"])
        guard case .problem(_, _, let tooLong) = long.items[0] else {
            Issue.record("not a problem")
            return
        }
        #expect(tooLong == .invalid(message: "The name is too long."))
        let dots = plan(BatchRenameSettings(find: "a", replaceWith: ".", applyTo: .both), ["a"])
        #expect(dots.items.map(outcome) == ["invalid:."])
        // Nothing left before the extension: not a hidden ".txt".
        let onlyExtension = plan(BatchRenameSettings(find: "notes", replaceWith: ""), ["notes.txt"])
        guard case .problem(_, _, let empty) = onlyExtension.items[0] else {
            Issue.record("not a problem")
            return
        }
        #expect(empty == .invalid(message: "The name can\u{2019}t be only an extension."))
    }

    @Test func skipsAnItemThatCantBeRenamedAndKeepsItsNameTaken() {
        let locked: [DiskPath: String] = ["/trip/locked.txt": "The item is locked."]
        let result = plan(
            BatchRenameSettings(mode: .format, customName: "x"), ["locked.txt", "b.txt"], cannotRename: locked)
        #expect(result.items.map(outcome) == ["cannotRename:x 1.txt", "x 2.txt"])
        #expect((result.skippedCount, result.blockingCount, result.renameCount) == (1, 0, 1))
        // Another item asking for the locked item's name finds it taken.
        let wanted = plan(
            BatchRenameSettings(find: "draft", replaceWith: "locked"), ["locked.txt", "draft.txt"],
            cannotRename: locked)
        #expect(wanted.items.map(outcome) == ["unchanged", "locked 2.txt"])
    }

    @Test func shortensANameThatANumberMakesTooLongAndHoldsOneThatCant() {
        let long = String(repeating: "a", count: 251) + ".txt"
        let shortened = plan(
            BatchRenameSettings(find: "x", replaceWith: String(repeating: "a", count: 251)), ["x.txt"],
            folderNames: ["x.txt", long])
        let stem = String(repeating: "a", count: 249)
        #expect(shortened.items.map(outcome) == ["\(stem) 2.txt"])
        #expect(segmentsOf(shortened.items[0]) == [seg("\(stem) 2", true), seg(".txt", false)])
        // Only the extension is long: nothing before it can give way.
        let ext = String(repeating: "e", count: 252)
        let held = plan(
            BatchRenameSettings(find: "x", replaceWith: "y"), ["x.\(ext)"], folderNames: ["x.\(ext)", "y.\(ext)"])
        #expect(held.items.map(outcome) == ["invalid:y 2.\(ext)"])
        #expect(held.blockingCount == 1)
    }

    @Test func warnsWhenANewNameStartsWithADot() {
        let result = plan(BatchRenameSettings(mode: .add, addText: ".", addWhere: .before), ["config"])
        guard case .rename(let name, _, _, _, _, let hidden) = result.items[0] else {
            Issue.record("not renamed")
            return
        }
        #expect(name == ".config")
        #expect(hidden)
    }

    @Test func settlesEachFolderOnItsOwnSearchResultsMayShareNamesAcrossFolders() {
        let result = BatchRename.planBatchRename(
            BatchRenamePlanInput(
                settings: BatchRenameSettings(find: "draft ", replaceWith: ""),
                items: [
                    item("draft notes.txt", path: "/a/draft notes.txt"),
                    item("draft notes.txt", path: "/b/draft notes.txt"),
                ],
                folders: [
                    "/a": BatchRenameFolder(names: ["draft notes.txt"], caseSensitive: false),
                    "/b": BatchRenameFolder(names: ["draft notes.txt", "notes.txt"], caseSensitive: false),
                ], now: now))
        #expect(result.items.map(outcome) == ["notes.txt", "notes 2.txt"])
    }

    @Test func takesAFolderItKnowsNothingOfToHoldOnlyTheItemsBeingRenamed() {
        let result = BatchRename.planBatchRename(
            BatchRenamePlanInput(
                settings: BatchRenameSettings(mode: .format, nameFormat: .date, dateSource: .created),
                items: [item("a.jpg", path: "/elsewhere/a.jpg"), item("b.jpg", path: "/elsewhere/b.jpg")], now: now))
        #expect(result.items.map(outcome) == ["File 2026-09-30.jpg", "File 2026-09-30 2.jpg"])
    }

    @Test func holdsNothingBackWhenTheSettingsThemselvesAreBrokenNothingIsRenamed() {
        let result = plan(BatchRenameSettings(find: "[", replaceWith: "", useRegex: true), ["a.txt"])
        #expect(result.settingsError != nil)
        #expect(result.renameCount == 0)
    }
}

/// The planning half of a batch rename: the names the plan gives are the ones the test then finds on the
/// disk. That the rename keeps the plan is the execution engine's; the plan itself is also checked, over 300
/// cases, by the batch-rename-plan golden.
struct PlanShownTests {
    private let format = BatchRenameSettings(mode: .format)

    private func planned(
        _ folderNames: [String], _ itemPaths: [String], _ settings: BatchRenameSettings, caseSensitive: Bool = false
    ) -> BatchRenamePlan {
        var folders: [DiskPath: BatchRenameFolder] = [:]
        for name in folderNames {
            let folder = BatchRename.parentPath(of: name)
            let leaf = String(name.dropFirst(folder.count + 1))
            folders[DiskPath(folder), default: BatchRenameFolder(names: [], caseSensitive: caseSensitive)]
                .names.append(leaf)
        }
        return BatchRename.planBatchRename(
            BatchRenamePlanInput(
                settings: settings,
                items: itemPaths.map { path in
                    item(String(path.dropFirst(BatchRename.parentPath(of: path).count + 1)), path: path)
                }, folders: folders, now: now))
    }

    // The agreement with the rename is checked against the execution engine; here the plan is checked for names
    // that clash in every way, a name given only once in a folder, none taken that was not free, and every old name
    // either kept or given up.
    @Test func plansNamesThatClashInEveryWayWithoutGivingAnyNameTwice() {
        let pool = [
            "a.jpg", "A.jpg", "b.jpg", "File 1.jpg", "File 2.jpg", "File 3.jpg", "File1.jpg", "File-1.jpg",
            "File_2.jpg", "file 1.JPG", "File 1 2.jpg", "R\u{E9}sum\u{E9}.jpg", "notes", "Notes.txt",
        ]
        var rng = SeededRandom(seed: 61)
        var renamed = 0
        for _ in 1...60 {
            let caseSensitive = rng.chance(0.25)
            func key(_ name: String) -> String { BatchRename.nameKey(name, caseSensitive: caseSensitive) }
            var onDisk: [String: String] = [:]
            for name in rng.shuffled(pool).prefix(rng.integer(2, 8)) { onDisk[key(name)] = name }
            let diskNames = Array(onDisk.values)
            let itemNames = Array(rng.shuffled(diskNames).prefix(rng.integer(1, diskNames.count)))
            var settings = rng.pick([
                BatchRenameSettings(mode: .format, separator: rng.pick([.space, .hyphen, .underscore, .none])),
                BatchRenameSettings(mode: .format, nameFormat: .counter, startAt: rng.integer(0, 3)),
                BatchRenameSettings(mode: .changeCase, caseStyle: rng.pick([.lower, .upper, .title])),
                BatchRenameSettings(
                    find: rng.pick(["a", "1", "File", " "]), replaceWith: rng.pick(["", "File", "2", "A"])),
                BatchRenameSettings(mode: .add, addText: rng.pick([" 1", "1", " 2"])),
            ])
            settings.onConflict = rng.pick([.number, .skip])
            let result = BatchRename.planBatchRename(
                BatchRenamePlanInput(
                    settings: settings, items: itemNames.map { item($0) },
                    folders: ["/trip": BatchRenameFolder(names: diskNames, caseSensitive: caseSensitive)], now: now))
            // The names the folder ends up with: kept ones and given ones.
            var after = Set(diskNames.map(key))
            for (name, planItem) in zip(itemNames, result.items) {
                if case .rename = planItem { after.remove(key(name)) }
            }
            for (name, planItem) in zip(itemNames, result.items) {
                if case .rename(let newName, _, _, _, _, _) = planItem {
                    renamed += 1
                    #expect(
                        after.insert(key(newName)).inserted, Comment(rawValue: "\(newName) given twice for \(name)"))
                }
            }
        }
        // Most cases rename something: the check isn't made on nothing.
        #expect(renamed > 40)
    }
}

// MARK: Checking the plan against the simplest way to settle clashes

/// mulberry32: the same numbers for the same seed, so a failure can be run again.
struct SeededRandom {
    private var state: UInt32

    init(seed: UInt32) { state = seed }

    mutating func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var value = state
        value = (value ^ (value >> 15)) &* (value | 1)
        value ^= value &+ ((value ^ (value >> 7)) &* (value | 61))
        return Double(value ^ (value >> 14)) / 4_294_967_296
    }

    mutating func chance(_ probability: Double) -> Bool { next() < probability }

    mutating func integer(_ least: Int, _ most: Int) -> Int { least + Int(next() * Double(most - least + 1)) }

    mutating func pick<T>(_ items: [T]) -> T { items[integer(0, items.count - 1)] }

    mutating func shuffled<T>(_ items: [T]) -> [T] {
        var keyed = items.map { (next(), $0) }
        keyed.sort { $0.0 < $1.0 }
        return keyed.map(\.1)
    }
}

private enum ClashCase {
    static func outcomeWithClash(_ planItem: BatchRenamePlanItem) -> String {
        if case .problem(_, _, let problem) = planItem {
            switch problem {
            case .taken(let byItem), .skippedTaken(let byItem):
                return "\(outcome(planItem)):\(byItem ? "batch" : "folder")"
            default: break
            }
        }
        return outcome(planItem)
    }

    /// The plan with Skip or Don't Rename, worked out the slow way: each item skipped keeps its old name, so the folder
    /// is settled again from the start until no new item is skipped.
    static func settle(_ input: BatchRenamePlanInput) -> [String] {
        let proposed = BatchRename.proposeNames(settings: input.settings, items: input.items, now: input.now).names
        let folder = input.folders["/trip"]
        func key(_ name: String) -> String { BatchRename.nameKey(name, caseSensitive: folder?.caseSensitive ?? false) }
        var result = input.items.map { _ in "unchanged" }
        var leftAsIs = Set<Int>()
        for (index, name) in proposed.enumerated() {
            guard case .renamed(let newName, _, _, let emptyName) = name else {
                leftAsIs.insert(index)
                continue
            }
            let invalid = emptyName || ItemNames.error(for: newName) != nil
            if invalid || input.cannotRename[DiskPath(input.items[index].path)] != nil {
                result[index] = "\(invalid ? "invalid" : "cannotRename"):\(newName)"
                leftAsIs.insert(index)
            }
        }
        var newlySkipped = true
        while newlySkipped {
            newlySkipped = false
            var taken = Set((folder?.names ?? []).map(key))
            var given = Set<String>()
            for (index, each) in input.items.enumerated() {
                if leftAsIs.contains(index) { taken.insert(key(each.name)) } else { taken.remove(key(each.name)) }
            }
            for (index, name) in proposed.enumerated() {
                guard !leftAsIs.contains(index), case .renamed(let newName, _, _, _) = name else { continue }
                if !taken.contains(key(newName)) {
                    taken.insert(key(newName))
                    given.insert(key(newName))
                    result[index] = newName
                    continue
                }
                let skip = input.settings.onConflict == .skip
                let by = given.contains(key(newName)) ? "batch" : "folder"
                result[index] = "\(skip ? "skippedTaken" : "taken"):\(newName):\(by)"
                if skip {
                    leftAsIs.insert(index)
                    newlySkipped = true
                }
            }
        }
        return result
    }

    /// A few numbered files, some of them selected in any order, renamed so that their new names often are each
    /// other's old ones or the unselected files'.
    static func random(_ rng: inout SeededRandom) -> BatchRenamePlanInput {
        var folderNames: [String] = []
        for number in 1...8 where rng.next() < 0.7 {
            folderNames.append("\(rng.next() < 0.8 ? "File" : "file") \(number).txt")
        }
        var selected: [String] = []
        for name in folderNames where rng.next() < 0.6 { selected.append(name) }
        selected = rng.shuffled(selected)
        var settings: BatchRenameSettings
        switch rng.integer(0, 2) {
        case 0: settings = BatchRenameSettings(mode: .format, startAt: rng.integer(1, 4), step: rng.integer(1, 2))
        case 1:
            settings = BatchRenameSettings(
                find: String(rng.integer(1, 8)), replaceWith: String(rng.integer(1, 9)))
        default: settings = BatchRenameSettings(mode: .changeCase, caseStyle: rng.next() < 0.5 ? .lower : .title)
        }
        settings.onConflict = rng.next() < 0.8 ? .skip : .block
        let locked = selected.first { _ in rng.next() < 0.1 }
        return BatchRenamePlanInput(
            settings: settings, items: selected.map { item($0) },
            folders: ["/trip": BatchRenameFolder(names: folderNames, caseSensitive: rng.next() < 0.3)],
            cannotRename: locked.map { ["/trip/\($0)": "The item is locked."] } ?? [:], now: now)
    }
}

/// A picture renamed with the sidecars the Previews view folds into it: their names are asked for with its own.
@Suite struct BatchRenameSidecarTests {
    private func picture(_ name: String, _ sidecars: [String]) -> BatchRenameItem {
        BatchRenameItem(path: "/trip/\(name)", name: name, sidecars: sidecars)
    }

    private func plan(
        _ settings: BatchRenameSettings, _ items: [BatchRenameItem], others: [String] = []
    ) -> BatchRenamePlan {
        let names = items.flatMap { [$0.name] + $0.sidecars } + others
        return BatchRename.planBatchRename(
            BatchRenamePlanInput(
                settings: settings, items: items,
                folders: ["/trip": BatchRenameFolder(names: names, caseSensitive: false)], now: now))
    }

    // Free names: the picture is renamed and nothing is said of its sidecars.
    @Test func freeNamesRenameThePicture() {
        let made = plan(
            BatchRenameSettings(mode: .add, addText: "-old"),
            [picture("IMG_1.JPG", ["IMG_1.xmp", "IMG_1.JPG.xmp"])])
        #expect(made.items.map(outcome) == ["IMG_1-old.JPG"])
        #expect(made.takenSidecars.isEmpty && made.blockingCount == 0)
    }

    // A sidecar's new name taken by another item: a number goes to the picture, so to its sidecars too.
    @Test func aSidecarsTakenNameNumbersThePicture() {
        let made = plan(
            BatchRenameSettings(mode: .add, addText: "-old"), [picture("IMG_1.JPG", ["IMG_1.xmp"])],
            others: ["IMG_1-old.xmp"])
        #expect(made.items.map(outcome) == ["IMG_1-old 2.JPG"])
        #expect(made.takenSidecars == [0: [0]])
    }

    // Skip leaves the picture as it is, sidecars and all; Hold holds the rename.
    @Test func skipAndHoldGoByTheSidecarsName() {
        let item = picture("IMG_1.JPG", ["IMG_1.xmp", "IMG_1.JPG.xmp"])
        let skipped = plan(
            BatchRenameSettings(mode: .add, addText: "-old", onConflict: .skip), [item],
            others: ["IMG_1-old.JPG.xmp"])
        #expect(skipped.items.map(outcome) == ["skippedTaken:IMG_1-old.JPG"])
        #expect(skipped.takenSidecars == [0: [1]] && skipped.skippedCount == 1)
        let held = plan(
            BatchRenameSettings(mode: .add, addText: "-old", onConflict: .block), [item],
            others: ["IMG_1-old.JPG.xmp"])
        #expect(held.items.map(outcome) == ["taken:IMG_1-old.JPG"])
        #expect(held.blockingCount == 1)
    }

    // Which form a sidecar's name is in goes by the folder's disk: `IMG_1.arw.xmp` beside `IMG_1.ARW` is in the whole
    // name's form where case doesn't count, and in the stem's where it does.
    @Test func aSidecarsFormGoesByTheFoldersCase() {
        let item = picture("IMG_1.ARW", ["IMG_1.arw.xmp"])
        func taken(caseSensitive: Bool) -> [Int: [Int]] {
            BatchRename.planBatchRename(
                BatchRenamePlanInput(
                    settings: BatchRenameSettings(mode: .add, addText: "-old"), items: [item],
                    folders: [
                        "/trip": BatchRenameFolder(
                            names: ["IMG_1.ARW", "IMG_1.arw.xmp", "IMG_1-old.arw.xmp"], caseSensitive: caseSensitive)
                    ], now: now)
            ).takenSidecars
        }
        // Case not counted: it asks for IMG_1-old.ARW.xmp, which IMG_1-old.arw.xmp has there.
        #expect(taken(caseSensitive: false) == [0: [0]])
        // Case counted: it asks for IMG_1-old.xmp, which is free.
        #expect(taken(caseSensitive: true).isEmpty)
    }

    // The picture's own name taken: said as before, not as a sidecar's.
    @Test func thePicturesOwnNameTakenIsNotASidecars() {
        let made = plan(
            BatchRenameSettings(mode: .add, addText: "-old", onConflict: .skip), [picture("IMG_1.JPG", ["IMG_1.xmp"])],
            others: ["IMG_1-old.JPG", "IMG_1-old.xmp"])
        #expect(made.items.map(outcome) == ["skippedTaken:IMG_1-old.JPG"])
        #expect(made.takenSidecars.isEmpty)
    }

    // A picture renamed gives its sidecars' old names up, so another picture's sidecar can take one; skipped, it keeps
    // them, so the picture that wanted one is skipped too.
    @Test func sidecarNamesGivenUpAndKeptAlongTheChain() {
        let doubled = BatchRenameSettings(find: "^(.)", replaceWith: "$1$1", useRegex: true, onConflict: .skip)
        // A.ARW's sidecar wants AA.xmp, which AA.JPG's sidecar gives up as it becomes AAA.xmp.
        let items = [picture("A.ARW", ["A.xmp"]), picture("AA.JPG", ["AA.xmp"])]
        #expect(plan(doubled, items).items.map(outcome) == ["AA.ARW", "AAA.JPG"])
        // AAA.xmp is taken: AA.JPG stays as it is with its AA.xmp, so A.ARW, wanting AA.xmp, stays too.
        let kept = plan(doubled, items, others: ["AAA.xmp"])
        #expect(kept.items.map(outcome) == ["skippedTaken:AA.ARW", "skippedTaken:AAA.JPG"])
        #expect(kept.takenSidecars == [1: [0]])
    }

    // A sidecar a RAW and its JPEG share, asked for by both: the name the first gives it is no clash for the second.
    @Test func aSharedSidecarAskedForByBothPicturesTakesOneName() {
        let trip = BatchRenameSettings(find: "IMG", replaceWith: "Trip")
        let items = [picture("IMG_1.ARW", ["IMG_1.xmp"]), picture("IMG_1.JPG", ["IMG_1.xmp"])]
        let made = plan(trip, items)
        #expect(made.items.map(outcome) == ["Trip_1.ARW", "Trip_1.JPG"])
        #expect(made.takenSidecars.isEmpty)
    }

    // Its new name taken: the two pictures are numbered together, so the sidecar takes one name still; skipped, both
    // stay as they are.
    @Test func aSharedSidecarsTakenNameNumbersOrSkipsBothPictures() {
        let items = [picture("IMG_1.ARW", ["IMG_1.xmp"]), picture("IMG_1.JPG", ["IMG_1.xmp"])]
        let numbered = plan(BatchRenameSettings(find: "IMG", replaceWith: "Trip"), items, others: ["Trip_1.xmp"])
        #expect(numbered.items.map(outcome) == ["Trip_1 2.ARW", "Trip_1 2.JPG"])
        #expect(numbered.takenSidecars == [0: [0], 1: [0]])
        let skipped = plan(
            BatchRenameSettings(find: "IMG", replaceWith: "Trip", onConflict: .skip), items, others: ["Trip_1.xmp"])
        #expect(skipped.items.map(outcome) == ["skippedTaken:Trip_1.ARW", "skippedTaken:Trip_1.JPG"])
    }

    // An item skipped keeps its old name, the new name both pictures gave the sidecar they share: both are skipped
    // along the chain, not only the last to ask for it, so the sidecar isn't left behind by the other.
    @Test func aSkipAlongTheChainSkipsBothPicturesOfASharedSidecar() {
        let doubled = BatchRenameSettings(find: "^(.)", replaceWith: "$1$1", useRegex: true, onConflict: .skip)
        let items = [
            picture("A1.ARW", ["A1.xmp"]), picture("A1.JPG", ["A1.xmp"]), picture("AA1.xmp", []),
        ]
        let made = plan(doubled, items, others: ["AAA1.xmp"])
        #expect(
            made.items.map(outcome) == ["skippedTaken:AA1.ARW", "skippedTaken:AA1.JPG", "skippedTaken:AAA1.xmp"])
    }

    // A copy of a sidecar a picture takes asks for its new name with the picture's, and is numbered with it when that
    // name is taken.
    @Test func aCopiedSidecarAsksForItsNameWithThePictures() {
        let raw = BatchRenameItem(path: "/trip/IMG_1.ARW", name: "IMG_1.ARW", copiedSidecars: ["IMG_1.xmp"])
        let trip = BatchRenameSettings(find: "IMG", replaceWith: "Trip")
        #expect(plan(trip, [raw], others: ["IMG_1.xmp"]).items.map(outcome) == ["Trip_1.ARW"])
        let numbered = plan(trip, [raw], others: ["IMG_1.xmp", "Trip_1.xmp"])
        #expect(numbered.items.map(outcome) == ["Trip_1 2.ARW"])
        #expect(numbered.takenSidecars == [0: [0]])
    }

    // A copy whose name is the sidecar's own as the disk compares names (only its case changed, case ignored) is
    // none: it holds nothing back.
    @Test func aCopyUnderTheSidecarsOwnNameHoldsNothingBack() {
        let raw = BatchRenameItem(path: "/trip/IMG_1.ARW", name: "IMG_1.ARW", copiedSidecars: ["IMG_1.xmp"])
        let lower = BatchRenameSettings(find: "IMG", replaceWith: "img", matchCase: true)
        let made = plan(lower, [raw], others: ["IMG_1.xmp"])
        #expect(made.items.map(outcome) == ["img_1.ARW"])
        #expect(made.takenSidecars.isEmpty)
    }

    // A copy is made before anything is renamed: a name another item of the batch gives up is still taken for it.
    @Test func aCopysNameIsTakenWhileAnItemStillHasIt() {
        let raw = BatchRenameItem(path: "/trip/A.ARW", name: "A.ARW", copiedSidecars: ["A.xmp"])
        let going = BatchRenameItem(path: "/trip/AA.xmp", name: "AA.xmp")
        let doubled = BatchRenameSettings(find: "^(.)", replaceWith: "$1$1", useRegex: true)
        // A.ARW's copy wants AA.xmp, which AA.xmp gives up becoming AAA.xmp: still there when the copy is made.
        let made = plan(doubled, [raw, going], others: ["A.xmp"])
        #expect(made.items.map(outcome) == ["AA 2.ARW", "AAA.xmp"])
    }

    // Two pictures given different names give their shared sidecar two: the second's is no name the first gave it.
    @Test func aSharedSidecarGivenTwoNamesIsAskedForTwice() {
        let items = [picture("IMG_1.ARW", ["IMG_1.xmp"]), picture("IMG_1.JPG", ["IMG_1.xmp"])]
        let made = plan(BatchRenameSettings(mode: .format), items)
        #expect(made.items.map(outcome) == ["File 1.ARW", "File 2.JPG"])
    }
}
