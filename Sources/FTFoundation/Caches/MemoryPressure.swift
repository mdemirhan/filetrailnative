// How the app's caches hear that macOS is short of memory, and how large a cache of pictures may grow on this Mac
import Foundation

/// How short of memory macOS says it is.
public enum MemoryPressureLevel: Sendable, Equatable {
    /// Short: each cache lets go of its oldest half.
    case warning
    /// Very short: caches of pictures let go of everything, the others of their oldest half.
    case critical
}

/// Tells the app's caches that macOS is short of memory. The app's caches sign up with `shared`, which listens to macOS
/// once for all of them, so every cache hears the same news at the same moment; each is told while its owner lives. A
/// test gives its cache one of its own, which only it tells.
@MainActor
public final class MemoryPressure {
    /// The app's: it listens to macOS from the first cache that signs up.
    public static let shared = MemoryPressure(listens: true)

    private struct Entry {
        weak var owner: AnyObject?
        let relieve: @MainActor (MemoryPressureLevel) -> Void
    }

    private var entries: [Entry] = []
    private let listens: Bool
    private var source: (any DispatchSourceMemoryPressure)?

    /// One that listens to macOS (`shared`), or that is only told (a test's).
    public init(listens: Bool = false) {
        self.listens = listens
    }

    /// How many caches are told now.
    public var subscriberCount: Int { entries.filter { $0.owner != nil }.count }

    /// Tells `relieve` of each warning while `owner` lives; `relieve` holds `owner` weakly, if at all.
    public func subscribe(_ owner: AnyObject, _ relieve: @escaping @MainActor (MemoryPressureLevel) -> Void) {
        entries.removeAll { $0.owner == nil }
        entries.append(Entry(owner: owner, relieve: relieve))
        listen()
    }

    /// Tells every cache that signed up and lives, in the order they did.
    public func tell(_ level: MemoryPressureLevel) {
        entries.removeAll { $0.owner == nil }
        for entry in entries where entry.owner != nil { entry.relieve(level) }
    }

    private func listen() {
        guard listens, source == nil else { return }
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            let event = source?.data ?? []
            MainActor.assumeIsolated { self?.tell(event.contains(.critical) ? .critical : .warning) }
        }
        source.resume()
        self.source = source
    }
}

/// How much memory a cache of pictures may take on this Mac: a share of its memory, no less than a floor and no more
/// than a cap, so a cache keeps more on a Mac that has more, and stays small enough on one that has little.
public enum MemoryBudget {
    /// `physicalMemory` divided by `divisor`, kept between `floor` and `cap` bytes.
    public static func share(of physicalMemory: UInt64, divisor: UInt64, floor: Int, cap: Int) -> Int {
        let share = Int(clamping: physicalMemory / max(1, divisor))
        return min(cap, max(floor, share))
    }

    public static let megabyte = 1 << 20
}
