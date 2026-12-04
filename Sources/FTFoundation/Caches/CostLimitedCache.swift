// A cache of pictures under a budget of memory, least recently used first out
import Foundation

/// A cache whose entries each cost some memory (a picture's bytes), kept under `costLimit` by letting the least
/// recently used go. Entries that cost nothing (the answer that a file has no picture) are kept in a list of their own,
/// at most `freeLimit` of them, so they never take a picture's place. Reading an entry makes it the most recently used
/// of its list. Its code is inlinable, as `LRUCache`'s is.
public struct CostLimitedCache<Key: Hashable, Value> {
    public var costLimit: Int { limit }
    @usableFromInline var limit: Int
    public let freeLimit: Int
    /// What the entries kept cost in all.
    @inlinable
    public var totalCost: Int { spent }
    @usableFromInline var spent = 0
    @usableFromInline let cost: (Value) -> Int
    @usableFromInline var costing: LRUCache<Key, Value>
    @usableFromInline var free: LRUCache<Key, Value>

    @inlinable
    public init(costLimit: Int, freeLimit: Int, cost: @escaping (Value) -> Int) {
        limit = costLimit
        self.freeLimit = freeLimit
        self.cost = cost
        costing = LRUCache(capacity: .max)
        free = LRUCache(capacity: freeLimit)
    }

    @inlinable
    public var count: Int { costing.count + free.count }
    /// How many entries cost something.
    @inlinable
    public var costingCount: Int { costing.count }

    @inlinable
    public func peek(_ key: Key) -> Value? { costing.peek(key) ?? free.peek(key) }

    /// The value for `key`, now the most recently used of its list.
    @inlinable
    public mutating func read(_ key: Key) -> Value? { costing.read(key) ?? free.read(key) }

    /// Keeps `value` for `key`, then lets the least recently used go while over the budget: never the one just kept.
    @inlinable
    public mutating func write(_ value: Value, for key: Key) {
        remove(key)
        let price = cost(value)
        guard price > 0 else {
            free.write(value, for: key)
            return
        }
        costing.write(value, for: key)
        spent += price
        trim(to: costLimit)
    }

    /// Changes the value for `key` without changing the order; the change must not change what it costs.
    @inlinable
    public mutating func modify(_ key: Key, _ change: (inout Value) -> Void) {
        if costing.contains(key) { costing.modify(key, change) } else { free.modify(key, change) }
    }

    /// Changes every value without changing the order; the change must not change what they cost.
    @inlinable
    public mutating func modifyAll(_ change: (inout Value) -> Void) {
        costing.modifyAll(change)
        free.modifyAll(change)
    }

    @inlinable
    @discardableResult
    public mutating func remove(_ key: Key) -> Value? {
        if let value = costing.remove(key) {
            spent -= cost(value)
            return value
        }
        return free.remove(key)
    }

    @inlinable
    public mutating func removeAll() {
        costing.removeAll()
        free.removeAll()
        spent = 0
    }

    /// A budget of `limit` from now on: the least recently used go while over it.
    @inlinable
    public mutating func setCostLimit(_ limit: Int) {
        self.limit = limit
        trim(to: limit)
    }

    /// Gives memory back as macOS asks: the oldest half of what costs, or all of it when very short; and the oldest
    /// half of what costs nothing.
    @inlinable
    public mutating func relieve(_ level: MemoryPressureLevel) {
        if level == .critical {
            costing.removeAll()
            spent = 0
        } else {
            trim(to: spent / 2, keepingOne: false)
        }
        free.keepNewest(free.count / 2)
    }

    /// What the costing entries whose key `matches` cost.
    @inlinable
    public func cost(where matches: (Key) -> Bool) -> Int {
        costing.nodesFromOldest.reduce(0) { total, node in matches(node.key) ? total + cost(node.value) : total }
    }

    /// Lets the least recently used costing entries whose key `mayGo` go until all cost at most `limit`; the others
    /// stay whatever they cost. Returns what was let go, in bytes.
    @inlinable
    @discardableResult
    public mutating func trim(to limit: Int, onlyWhere mayGo: (Key) -> Bool) -> Int {
        guard spent > limit else { return 0 }
        var freed = 0
        for node in costing.nodesFromOldest where spent > limit && mayGo(node.key) {
            guard let dropped = costing.remove(node.key) else { continue }
            let bytes = cost(dropped)
            spent -= bytes
            freed += bytes
        }
        return freed
    }

    /// Lets the least recently used costing entries go until they cost at most `limit`; while keeping one, the most
    /// recent stays whatever it costs.
    @inlinable
    mutating func trim(to limit: Int, keepingOne: Bool = true) {
        while spent > limit, costing.count > (keepingOne ? 1 : 0), let dropped = costing.removeOldest() {
            spent -= cost(dropped)
        }
    }
}
