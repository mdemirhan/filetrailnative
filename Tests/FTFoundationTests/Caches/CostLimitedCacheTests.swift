// The cache of pictures under a budget of memory, and how the app's caches hear macOS is short of memory
import FTFoundation
import FTTestSupport
import Testing

@Suite struct CostLimitedCacheTests {
    /// A cache whose values are their own cost: 0 is an entry that costs nothing.
    private func cache(costLimit: Int = 10, freeLimit: Int = 3) -> CostLimitedCache<String, Int> {
        CostLimitedCache(costLimit: costLimit, freeLimit: freeLimit) { $0 }
    }

    @Test func theLeastRecentlyUsedGoWhileOverTheBudget() {
        var cache = cache()
        cache.write(4, for: "a")
        cache.write(4, for: "b")
        #expect(cache.read("a") == 4)
        cache.write(4, for: "c")
        // 12 is over 10: "b", read least recently, goes.
        #expect(cache.peek("b") == nil && cache.peek("a") == 4 && cache.peek("c") == 4)
        #expect(cache.totalCost == 8)
    }

    @Test func oneEntryOverTheBudgetIsKeptAlone() {
        var cache = cache()
        cache.write(4, for: "a")
        cache.write(25, for: "big")
        #expect(cache.peek("a") == nil && cache.peek("big") == 25)
        #expect(cache.totalCost == 25 && cache.costingCount == 1)
    }

    @Test func whatCostsNothingIsKeptApartAndCounted() {
        var cache = cache(costLimit: 8, freeLimit: 2)
        cache.write(8, for: "picture")
        for name in ["x", "y", "z"] { cache.write(0, for: name) }
        // The free ones never push a picture out, and keep their own count.
        #expect(cache.peek("picture") == 8)
        #expect(cache.peek("x") == nil && cache.peek("y") == 0 && cache.peek("z") == 0)
        #expect(cache.count == 3 && cache.costingCount == 1 && cache.totalCost == 8)
    }

    // Trimmed to a limit with some entries kept whatever they cost: the least recently used of the others go, only as
    // many as bring the cost down to the limit, and what they cost is said.
    @Test func aTrimLetsGoOnlyOfWhatMayGo() {
        var cache = cache(costLimit: 100)
        for (name, cost) in [("old", 3), ("kept", 5), ("middle", 4), ("new", 2)] { cache.write(cost, for: name) }
        #expect(cache.cost(where: { $0 != "kept" }) == 9)
        // 14 down to 9: "old" (3) and "middle" (4) go, the oldest first; "kept" stays, "new" isn't needed.
        #expect(cache.trim(to: 9) { $0 != "kept" } == 7)
        #expect(cache.peek("old") == nil && cache.peek("middle") == nil)
        #expect(cache.peek("kept") == 5 && cache.peek("new") == 2 && cache.totalCost == 7)
        // Under the limit already: nothing goes.
        #expect(cache.trim(to: 7) { _ in true } == 0 && cache.totalCost == 7)
        // Nothing that may go is left to bring it down: what may not stays over the limit.
        #expect(cache.trim(to: 0) { $0 == "new" } == 2 && cache.peek("kept") == 5 && cache.totalCost == 5)
    }

    @Test func anEntryWrittenAgainMovesToItsList() {
        var cache = cache()
        cache.write(0, for: "a")
        cache.write(6, for: "a")
        #expect(cache.count == 1 && cache.totalCost == 6)
        cache.write(0, for: "a")
        #expect(cache.count == 1 && cache.totalCost == 0 && cache.costingCount == 0)
        #expect(cache.remove("a") == 0 && cache.count == 0)
    }

    @Test func modifyingKeepsWhatItCosts() {
        var cache = CostLimitedCache<String, (cost: Int, note: String)>(costLimit: 10, freeLimit: 2) { $0.cost }
        cache.write((4, "old"), for: "a")
        cache.write((0, "old"), for: "b")
        cache.modify("a") { $0.note = "new" }
        cache.modifyAll { $0.note += "!" }
        #expect(cache.peek("a")?.note == "new!" && cache.peek("b")?.note == "old!")
        #expect(cache.totalCost == 4)
    }

    @Test func aWarningGivesBackHalfAndACriticalOneEveryPicture() {
        var cache = cache(costLimit: 100, freeLimit: 10)
        for (index, cost) in [10, 20, 30, 40].enumerated() { cache.write(cost, for: "p\(index)") }
        for index in 0..<4 { cache.write(0, for: "f\(index)") }
        cache.relieve(.warning)
        // Under half of 100: the oldest go until 40 or less is left; and the oldest half of the free ones.
        #expect(cache.totalCost == 40 && cache.peek("p3") == 40)
        #expect(cache.peek("f0") == nil && cache.peek("f1") == nil && cache.peek("f3") == 0)
        cache.relieve(.critical)
        #expect(cache.totalCost == 0 && cache.costingCount == 0)
        #expect(cache.count == 1)
    }

    // A few thousand writes, reads and removals at random: the cost counted is what is kept, never over the budget
    // but for one entry alone, and the free ones within their count.
    @Test func whatIsCountedIsWhatIsKept() {
        var generator = SeededGenerator(seed: 2026)
        var cache = cache(costLimit: 50, freeLimit: 5)
        var keys = Set<String>()
        for _ in 0..<5_000 {
            let key = "k\(Int.random(in: 0..<30, using: &generator))"
            switch Int.random(in: 0..<4, using: &generator) {
            case 0, 1:
                cache.write(Int.random(in: 0..<20, using: &generator), for: key)
                keys.insert(key)
            case 2: _ = cache.read(key)
            default: cache.remove(key)
            }
            let kept = keys.compactMap { cache.peek($0) }
            #expect(kept.reduce(0, +) == cache.totalCost)
            #expect(cache.totalCost <= 50 || cache.costingCount == 1)
            #expect(kept.filter { $0 == 0 }.count <= 5)
        }
    }
}

@MainActor
@Suite struct MemoryPressureTests {
    private final class Owner {}

    // Each cache is told in the order it signed up, while its owner lives.
    @Test func eachCacheIsToldWhileItsOwnerLives() {
        let pressure = MemoryPressure()
        var told: [String] = []
        let kept = Owner()
        var gone: Owner? = Owner()
        pressure.subscribe(kept) { told.append("kept \($0)") }
        pressure.subscribe(gone!) { told.append("gone \($0)") }
        pressure.tell(.warning)
        #expect(told == ["kept warning", "gone warning"])
        gone = nil
        pressure.tell(.critical)
        #expect(told == ["kept warning", "gone warning", "kept critical"])
        #expect(pressure.subscriberCount == 1)
    }
}

@Suite struct MemoryBudgetTests {
    @Test func aShareOfTheMacsMemoryBetweenAFloorAndACap() {
        let megabyte = MemoryBudget.megabyte
        func share(_ gigabytes: UInt64) -> Int {
            MemoryBudget.share(of: gigabytes << 30, divisor: 64, floor: 128 * megabyte, cap: 512 * megabyte)
        }
        #expect(share(4) == 128 * megabyte)
        #expect(share(16) == 256 * megabyte)
        #expect(share(32) == 512 * megabyte)
        #expect(share(128) == 512 * megabyte)
    }
}
