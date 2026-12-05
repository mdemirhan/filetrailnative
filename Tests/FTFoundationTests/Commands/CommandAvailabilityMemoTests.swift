import Foundation
import Testing

@testable import FTFoundation

@MainActor
struct CommandAvailabilityMemoTests {
    private let folder = "/Users/me/Documents"

    /// A context over `entries`, all selected, in the list or the folder tree.
    private func context(_ entries: [CommandEntry], pane: FocusedPane = .content) -> CommandAvailabilityContext {
        CommandAvailabilityContext(
            shortcutContext: ShortcutContext(focusedPane: pane), currentPath: folder,
            selectedPathsInViewOrder: entries.map(\.path), activeContentEntries: entries, listShowsItems: true,
            hasSelectedEntry: !entries.isEmpty, homePath: "/Users/me")
    }

    private var mixed: [CommandEntry] {
        [
            CommandEntry(path: folder + "/a.jpg", kind: .file), CommandEntry(path: folder + "/Kept", kind: .directory),
            CommandEntry(path: folder + "/b.zip", kind: .file), CommandEntry(path: folder + "/c.txt", kind: .alias),
            CommandEntry(path: folder + "/d", kind: .symlinkDirectory),
            CommandEntry(path: folder + "/e.app", kind: .bundle),
        ]
    }

    // Asked again for the same context (the lead moved, which the context doesn't hold), the answers kept are given;
    // another selection works them out afresh; an answerer kept past its context answers for its own context, not
    // from the newer one's answers.
    @Test func answersAreKeptWhileTheContextDecidesAlike() {
        let memo = CommandAvailabilityMemo()
        let all = context(mixed)
        let answers = memo.answering(all)
        for command in AppCommand.allCases {
            #expect(answers(command) == CommandAvailability.canRun(command, all))
        }
        let moved = memo.answering(context(mixed))
        #expect(AppCommand.allCases.allSatisfy { moved($0) == CommandAvailability.canRun($0, all) })
        let one = context(Array(mixed.prefix(1)))
        let narrowed = memo.answering(one)
        #expect(AppCommand.allCases.allSatisfy { narrowed($0) == CommandAvailability.canRun($0, one) })
        #expect(AppCommand.allCases.allSatisfy { answers($0) == CommandAvailability.canRun($0, all) })
        #expect(
            AppCommand.allCases.contains { CommandAvailability.canRun($0, all) != CommandAvailability.canRun($0, one) },
            "the two selections differ somewhere, so the check above means something")
    }
}
