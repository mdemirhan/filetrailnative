// A cache that lets its least recently used entries go first, each step in constant time
import Foundation

/// A cache that drops its least recently used entry when it holds `capacity` and another comes. Reading an entry
/// makes it the most recently used. Entries are kept in a list from the oldest to the newest, so finding, moving and
/// dropping one takes the same time however many there are: the app's caches hold tens of thousands. Its code is
/// inlinable, so each module that uses it has it made for its own keys and values: it is looked up as items scroll.
public struct LRUCache<Key: Hashable, Value> {
    @usableFromInline
    struct Node {
        @usableFromInline var key: Key
        @usableFromInline var value: Value
        /// The next older and the next newer entry, by their place in `nodes`.
        @usableFromInline var older: Int?
        @usableFromInline var newer: Int?

        @inlinable
        init(key: Key, value: Value, older: Int?, newer: Int?) {
            self.key = key
            self.value = value
            self.older = older
            self.newer = newer
        }
    }

    /// At most this many entries; setting it lower lets the oldest go.
    public var capacity: Int {
        didSet { if count > capacity { keepNewest(capacity) } }
    }
    @usableFromInline var nodes: [Node?] = []
    @usableFromInline var places: [Key: Int] = [:]
    /// The places in `nodes` let go of, for the next entries.
    @usableFromInline var free: [Int] = []
    @usableFromInline var oldest: Int?
    @usableFromInline var newest: Int?

    @inlinable
    public init(capacity: Int) {
        self.capacity = capacity
    }

    @inlinable
    public var count: Int { places.count }

    @inlinable
    public func contains(_ key: Key) -> Bool { places[key] != nil }

    /// The value for `key`, now the most recently used.
    @inlinable
    public mutating func read(_ key: Key) -> Value? {
        guard let place = places[key] else { return nil }
        moveToNewest(place)
        return nodes[place]?.value
    }

    /// The value for `key`, without changing the order.
    @inlinable
    public func peek(_ key: Key) -> Value? {
        places[key].flatMap { nodes[$0]?.value }
    }

    /// Writes `value` for `key`, now the most recently used; returns the least recently used entry dropped to make
    /// room, if one was.
    @inlinable
    @discardableResult
    public mutating func write(_ value: Value, for key: Key) -> Value? {
        if let place = places[key] {
            nodes[place]?.value = value
            moveToNewest(place)
            return nil
        }
        var dropped: Value?
        if count >= capacity { dropped = removeOldest() }
        guard capacity > 0 else { return dropped }
        let node = Node(key: key, value: value, older: newest, newer: nil)
        let place: Int
        if let reused = free.popLast() {
            nodes[reused] = node
            place = reused
        } else {
            nodes.append(node)
            place = nodes.count - 1
        }
        if let newest { nodes[newest]?.newer = place }
        newest = place
        if oldest == nil { oldest = place }
        places[key] = place
        return dropped
    }

    /// Changes the value for `key`, if there is one, without changing the order.
    @inlinable
    public mutating func modify(_ key: Key, _ change: (inout Value) -> Void) {
        guard let place = places[key], var node = nodes[place] else { return }
        change(&node.value)
        nodes[place] = node
    }

    /// Changes every value, without changing the order.
    @inlinable
    public mutating func modifyAll(_ change: (inout Value) -> Void) {
        for place in places.values {
            guard var node = nodes[place] else { continue }
            change(&node.value)
            nodes[place] = node
        }
    }

    /// Drops the least recently used entry and returns its value.
    @inlinable
    @discardableResult
    public mutating func removeOldest() -> Value? {
        guard let oldest, let node = nodes[oldest] else { return nil }
        drop(oldest, node)
        return node.value
    }

    /// Drops the oldest entries until at most `count` are left; once under a quarter of its room is used, as when a
    /// cache is halved again and again while macOS is short of memory, the room left empty is given back.
    @inlinable
    public mutating func keepNewest(_ count: Int) {
        let kept = max(0, count)
        guard self.count > kept else { return }
        if kept == 0 {
            removeAll()
            return
        }
        while self.count > kept { removeOldest() }
        if self.count < nodes.count / 4 { compact() }
    }

    /// Drops the entry for `key` and returns its value.
    @inlinable
    @discardableResult
    public mutating func remove(_ key: Key) -> Value? {
        guard let place = places[key], let node = nodes[place] else { return nil }
        drop(place, node)
        return node.value
    }

    @inlinable
    public mutating func removeAll() {
        nodes = []
        places = [:]
        free = []
        oldest = nil
        newest = nil
    }

    /// Drops every entry whose key `matches`.
    @inlinable
    public mutating func removeAll(where matches: (Key) -> Bool) {
        for key in Array(places.keys) where matches(key) { remove(key) }
    }

    /// The values from the oldest to the newest.
    @inlinable
    public var valuesFromOldest: [Value] { nodesFromOldest.map(\.value) }

    @inlinable
    var nodesFromOldest: [Node] {
        var found: [Node] = []
        found.reserveCapacity(count)
        var place = oldest
        while let current = place, let node = nodes[current] {
            found.append(node)
            place = node.newer
        }
        return found
    }

    @inlinable
    mutating func drop(_ place: Int, _ node: Node) {
        unlink(place)
        places[node.key] = nil
        nodes[place] = nil
        free.append(place)
    }

    /// Writes the entries kept again, from the oldest, into storage of their own size.
    @inlinable
    mutating func compact() {
        let kept = nodesFromOldest
        removeAll()
        for node in kept { write(node.value, for: node.key) }
    }

    @inlinable
    mutating func moveToNewest(_ place: Int) {
        guard place != newest else { return }
        unlink(place)
        nodes[place]?.older = newest
        nodes[place]?.newer = nil
        if let newest { nodes[newest]?.newer = place }
        newest = place
        if oldest == nil { oldest = place }
    }

    @inlinable
    mutating func unlink(_ place: Int) {
        guard let node = nodes[place] else { return }
        if let older = node.older { nodes[older]?.newer = node.newer } else { oldest = node.newer }
        if let newer = node.newer { nodes[newer]?.older = node.older } else { newest = node.older }
        nodes[place]?.older = nil
        nodes[place]?.newer = nil
    }
}
