// Whether each command can run, worked out once for what the window knows and kept until that changes
import Foundation

/// The answers of `CommandAvailability.canRun` for the context the window last asked with, each worked out the first
/// time it is asked. The menu bar and the toolbar ask for every command at each change, and many of the rules go
/// through every selected item: with thousands selected, the Viewer's arrows, which move only the lead, would work them
/// all out again at each step though no answer changes: the context holds only whether an item leads, not which.
@MainActor
public final class CommandAvailabilityMemo {
    private var context: CommandAvailabilityContext?
    private var answers: [AppCommand: Bool] = [:]
    /// Counts the contexts answered for, so an answerer kept past its context works its answers out afresh.
    private var generation = 0

    public init() {}

    /// What answers for `context`: the answers kept where the context decides as the last one did, else none yet.
    /// Compared once here, so asking for every command costs one comparison of the contexts.
    public func answering(_ context: CommandAvailabilityContext) -> (AppCommand) -> Bool {
        if self.context != context {
            self.context = context
            answers = [:]
            generation += 1
        }
        let asked = generation
        return { [weak self] command in
            guard let self, self.generation == asked else { return CommandAvailability.canRun(command, context) }
            if let known = self.answers[command] { return known }
            let answer = CommandAvailability.canRun(command, context)
            self.answers[command] = answer
            return answer
        }
    }
}
