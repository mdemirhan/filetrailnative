// The cache that lets its least recently used entries go first
import FTFoundation
import FTTestSupport
import Testing

@Suite struct LRUCacheTests {
    @Test func dropsTheLeastRecentlyUsedEntryWhenFull() {
        var cache = LRUCache<String, Int>(capacity: 3)
        cache.write(1, for: "a")
        cache.write(2, for: "b")
        cache.write(3, for: "c")
        // Reading makes "a" the most recently used; peeking changes nothing.
        #expect(cache.read("a") == 1)
        #expect(cache.peek("b") == 2)
        #expect(cache.write(4, for: "d") == 2)
        #expect(!cache.contains("b"))
        #expect(cache.valuesFromOldest == [3, 1, 4])
    }

    @Test func writingAnExistingKeyReplacesItWithoutDroppingAnother() {
        var cache = LRUCache<String, Int>(capacity: 2)
        cache.write(1, for: "a")
        cache.write(2, for: "b")
        #expect(cache.write(3, for: "a") == nil)
        #expect(cache.count == 2 && cache.peek("a") == 3)
        // "a" was written last, so "b" goes first.
        cache.write(4, for: "c")
        #expect(!cache.contains("b") && cache.valuesFromOldest == [3, 4])
    }

    @Test func modifyingKeepsTheOrder() {
        var cache = LRUCache<String, Int>(capacity: 3)
        for (value, key) in ["a", "b", "c"].enumerated() { cache.write(value, for: key) }
        cache.modify("a") { $0 += 10 }
        cache.modifyAll { $0 *= 2 }
        #expect(cache.valuesFromOldest == [20, 2, 4])
        cache.modify("missing") { $0 = 99 }
        #expect(cache.count == 3)
    }

    @Test func entriesCanBeTakenOutAnywhere() {
        var cache = LRUCache<String, Int>(capacity: 4)
        for (value, key) in ["a", "b", "c", "d"].enumerated() { cache.write(value, for: key) }
        #expect(cache.remove("b") == 1)
        #expect(cache.remove("b") == nil)
        #expect(cache.removeOldest() == 0)
        cache.removeAll { $0 == "d" }
        #expect(cache.valuesFromOldest == [2])
        // The places freed are used again.
        for (value, key) in ["e", "f", "g"].enumerated() { cache.write(10 + value, for: key) }
        #expect(cache.valuesFromOldest == [2, 10, 11, 12])
        cache.removeAll()
        #expect(cache.count == 0 && cache.removeOldest() == nil && cache.valuesFromOldest.isEmpty)
    }

    @Test func keepingTheNewestOrLoweringTheCapacityLetsTheOldestGo() {
        var cache = LRUCache<Int, Int>(capacity: 10)
        for index in 0..<10 { cache.write(index, for: index) }
        cache.keepNewest(6)
        #expect(cache.valuesFromOldest == [4, 5, 6, 7, 8, 9])
        cache.capacity = 3
        #expect(cache.valuesFromOldest == [7, 8, 9])
        cache.capacity = 0
        #expect(cache.count == 0)
        // With no room, nothing is kept.
        cache.write(1, for: 1)
        #expect(cache.count == 0)
    }

    // Halved to under a quarter of its room, it is written again into room of its own size, in the same order, and
    // still lets the least recently used go once it is full again.
    @Test func aCacheMostlyEmptiedKeepsItsOrderAndItsRoomToGrow() {
        var cache = LRUCache<Int, Int>(capacity: 16)
        for index in 0..<16 { cache.write(index, for: index) }
        cache.keepNewest(3)
        #expect(cache.valuesFromOldest == [13, 14, 15])
        #expect(cache.read(13) == 13)
        for index in 100..<113 { cache.write(index, for: index) }
        #expect(cache.count == 16 && cache.valuesFromOldest.prefix(3) == [14, 15, 13])
        cache.write(200, for: 200)
        #expect(!cache.contains(14) && cache.contains(15) && cache.count == 16)
    }

    // Against a plain list of the same operations, a few thousand at random: the same values in the same order,
    // through halvings that leave the cache mostly empty and give back its room.
    @Test func behavesAsAPlainListWould() {
        var generator = SeededGenerator(seed: 2026)
        var cache = LRUCache<Int, Int>(capacity: 40)
        var model: [(key: Int, value: Int)] = []
        func touch(_ key: Int) {
            guard let place = model.firstIndex(where: { $0.key == key }) else { return }
            model.append(model.remove(at: place))
        }
        for step in 0..<5_000 {
            let key = Int.random(in: 0..<60, using: &generator)
            switch Int.random(in: 0..<21, using: &generator) {
            case 0..<8:
                cache.write(step, for: key)
                if let place = model.firstIndex(where: { $0.key == key }) { model.remove(at: place) }
                if model.count >= 40 { model.removeFirst() }
                model.append((key, step))
            case 8..<12:
                #expect(cache.read(key) == model.first(where: { $0.key == key })?.value)
                touch(key)
            case 12..<16:
                #expect(cache.remove(key) == model.first(where: { $0.key == key })?.value)
                model.removeAll { $0.key == key }
            case 16..<20:
                #expect(cache.removeOldest() == model.first?.value)
                if !model.isEmpty { model.removeFirst() }
            default:
                let kept = Int.random(in: 0..<8, using: &generator)
                cache.keepNewest(kept)
                model.removeFirst(max(0, model.count - kept))
                #expect(cache.valuesFromOldest == model.map(\.value))
            }
            #expect(cache.count == model.count)
        }
        #expect(cache.valuesFromOldest == model.map(\.value))
    }
}
