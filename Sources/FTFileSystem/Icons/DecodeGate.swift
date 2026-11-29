import FTFoundation
import Foundation
import os

/// Lets a few pictures be decoded at once, the rest waiting in line without a thread.
///
/// Decoding a very large picture takes hundreds of megabytes and every core for a while, and can't be stopped once
/// begun. One scrolled past is told to stop, and its place in the load queue goes to the next after a moment whether
/// it has or not: without the gate, a folder of such pictures scrolled through fast had as many decodes going as
/// places were given up. One no longer wanted when its turn comes, or while it waits, is not begun at all.
///
/// A decode that hasn't returned `stallAfter` seconds after it began is reading a file on a disk that stopped answering
/// (a share gone away), which nothing ends: its place is given to the next in line then, so that two such files don't
/// keep every picture of every folder waiting until the disk gives up. No more than `maxStalled` are let go of this way,
/// each still holding its thread; one that returns after all gives back nothing more.
final class DecodeGate: Sendable {
    private struct State {
        var free: Int
        var nextID = 0
        var waiting: [(id: Int, go: CheckedContinuation<Bool, Never>)] = []
        /// The decodes under way that hold a place.
        var running = Set<Int>()
        /// Those whose place was given up before they returned.
        var stalled = Set<Int>()
    }

    private let state: OSAllocatedUnfairLock<State>
    private let stallAfter: TimeInterval
    private let maxStalled: Int

    init(limit: Int, stallAfter: TimeInterval = 5, maxStalled: Int = 8) {
        state = OSAllocatedUnfairLock(initialState: State(free: limit))
        self.stallAfter = stallAfter
        self.maxStalled = maxStalled
    }

    /// How many wait in line, for a test.
    var waitingCount: Int { state.withLock { $0.waiting.count } }
    /// How many gave up their place without returning, for a test.
    var stalledCount: Int { state.withLock { $0.stalled.count } }

    /// Runs `work` off the caller once it is its turn; nil, without running it, when the task is cancelled by then.
    func run<T: Sendable>(_ work: @escaping @Sendable () -> T?) async -> T? {
        guard let id = await enter() else { return nil }
        let stall = DispatchWorkItem { [self] in giveUpPlace(of: id) }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + stallAfter, execute: stall)
        let result = await BlockingWork.run { work() }
        stall.cancel()
        finished(id)
        return result
    }

    /// The decode `id` hasn't returned: its place goes to the next in line, unless as many are stalled already.
    private func giveUpPlace(of id: Int) {
        let given = state.withLock { state -> Bool in
            guard state.running.contains(id), state.stalled.count < maxStalled else { return false }
            state.running.remove(id)
            state.stalled.insert(id)
            return true
        }
        if given { leave() }
    }

    /// The decode `id` returned: its place goes to the next, or back to the free ones, unless it was given up already.
    private func finished(_ id: Int) {
        let holds = state.withLock { state -> Bool in
            state.stalled.remove(id)
            return state.running.remove(id) != nil
        }
        if holds { leave() }
    }

    /// Waits for a place: the decode's number once it has one, holding it; nil when the task is cancelled first.
    private func enter() async -> Int? {
        let id = state.withLock { state -> Int in
            state.nextID += 1
            return state.nextID
        }
        let admitted = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let cancelled = Task.isCancelled
                let answer: Bool? = state.withLock { state in
                    if cancelled { return false }
                    if state.free > 0 {
                        state.free -= 1
                        return true
                    }
                    state.waiting.append((id, continuation))
                    return nil
                }
                if let answer { continuation.resume(returning: answer) }
            }
        } onCancel: {
            let waiter = state.withLock { state -> CheckedContinuation<Bool, Never>? in
                guard let index = state.waiting.firstIndex(where: { $0.id == id }) else { return nil }
                return state.waiting.remove(at: index).go
            }
            waiter?.resume(returning: false)
        }
        guard admitted else { return nil }
        state.withLock { _ = $0.running.insert(id) }
        return id
    }

    private func leave() {
        let next = state.withLock { state -> CheckedContinuation<Bool, Never>? in
            if state.waiting.isEmpty {
                state.free += 1
                return nil
            }
            return state.waiting.removeFirst().go
        }
        next?.resume(returning: true)
    }
}
