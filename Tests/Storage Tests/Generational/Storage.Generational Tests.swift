#if Generational
    import Ordinal
    import Memory
    import Store
    import Cardinal
    import Index
    import Storage
    import Tagged
    import Testing

    private typealias Slots<Element: ~Copyable> =
        Storage<Memory.Allocator<Memory.Heap>.Pool>.Generational<Element>

    private final class Probe {
        private(set) var destroyed: [Int] = []
    }

    extension Probe {
        func record(_ id: Int) { destroyed.append(id) }
        var sorted: [Int] { destroyed.sorted() }
    }

    private final class Item {
        let id: Int
        var value: Int
        let probe: Probe
        init(_ id: Int, value: Int = 0, in probe: Probe) {
            self.id = id
            self.value = value
            self.probe = probe
        }
        deinit { probe.record(id) }
    }

    extension Item {
        func bump() { value += 1 }
    }

    enum `Storage.Generational Tests` {}

    extension `Storage.Generational Tests` {
        @Suite
        struct `Storage Generational Tests` {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
            @Suite struct Integration {}

            @Test
            func `forEach visits each occupied slot once and no freed one`() throws {
                var slots = try Slots<Int>(slotCapacity: typedCount(4))
                _ = slots.insert(10)
                let second = slots.insert(20)
                _ = slots.insert(30)
                _ = slots.remove(second)
                var seen: [Int] = []
                slots.forEach { seen.append(copy $0) }
                #expect(seen.sorted() == [10, 30])
            }

            @Test
            func `reserve with a minimum at or below capacity changes nothing`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(4))
                let h = s.insert(7)
                try s.reserve(minimum: typedCount(2))
                try s.reserve(minimum: typedCount(4))
                let capacity = s.capacity
                #expect(capacity == typedCount(4))
                let held = s.contains(h)
                #expect(held)
                let v = s[h]
                #expect(v == 7)
            }

            @Test
            func `grow preserves the incarnation history — live handles resolve, stale stay stale`() throws {
                let probe = Probe()
                do {
                    var s = try Slots<Item>(slotCapacity: typedCount(2))
                    let hStale = s.insert(Item(1, in: probe))
                    _ = s.remove(hStale)
                    let hLive = s.insert(Item(2, value: 20, in: probe))
                    let hAlso = s.insert(Item(3, value: 30, in: probe))
                    try s.reserve(minimum: typedCount(8))
                    let grown = s.capacity
                    #expect(grown == typedCount(8))
                    let liveHeld = s.contains(hLive) && s.contains(hAlso)
                    #expect(liveHeld)
                    let staleHeld = s.contains(hStale)
                    #expect(!staleHeld)
                    let v = s[hLive].value
                    #expect(v == 20)

                    let h4 = s.insert(Item(4, value: 40, in: probe))
                    let v4 = s[h4].value
                    #expect(v4 == 40)
                    let n = s.count
                    #expect(n == typedCount(3))

                    let midGrow = probe.sorted
                    #expect(midGrow == [1])
                }

                let all = probe.sorted
                #expect(all == [1, 2, 3, 4])
            }

            @Test
            func `insert Contains Subscript`() throws {
                let probe = Probe()
                var s = try Slots<Item>(slotCapacity: typedCount(4))
                let h = s.insert(Item(1, value: 10, in: probe))
                let has = s.contains(h)
                let cnt = s.count
                let v = s[h].value
                #expect(has)
                #expect(cnt == typedCount(1))
                #expect(v == 10)
                s[h].bump()
                let v2 = s[h].value
                #expect(v2 == 11)
            }

            @Test
            func `remove Returns Element And Stales Handle`() throws {
                let probe = Probe()
                var s = try Slots<Item>(slotCapacity: typedCount(4))
                let h = s.insert(Item(7, value: 70, in: probe))
                let removed = s.remove(h)
                let id = removed?.id
                let val = removed?.value
                let stillThere = s.contains(h)
                let cnt = s.count
                let dEmpty = probe.destroyed.isEmpty
                #expect(id == 7)
                #expect(val == 70)
                #expect(!stillThere)
                #expect(cnt == typedCount(0))
                #expect(dEmpty)
                _ = consume removed
                let dAfter = probe.destroyed
                #expect(dAfter == [7])
            }

            @Test
            func `reuse After Remove Stales Old Handle`() throws {
                let probe = Probe()
                var s = try Slots<Item>(slotCapacity: typedCount(2))
                let h1 = s.insert(Item(1, value: 10, in: probe))
                _ = s.remove(h1)
                let h2 = s.insert(Item(2, value: 20, in: probe))
                let oldStale = s.contains(h1)
                let newLive = s.contains(h2)
                let v = s[h2].value
                #expect(!oldStale)
                #expect(newLive)
                #expect(v == 20)
            }

            @Test
            func `teardown Destroys Occupied Once`() throws {
                let probe = Probe()
                do {
                    var s = try Slots<Item>(slotCapacity: typedCount(8))
                    _ = s.insert(Item(1, in: probe))
                    _ = s.insert(Item(2, in: probe))
                    _ = s.insert(Item(3, in: probe))
                }
                let ds = probe.sorted
                #expect(ds == [1, 2, 3])
            }
        }
    }

    extension `Storage.Generational Tests`.`Storage Generational Tests` {
        @Test
        func `handle(at:) reconstructs exactly the live handle and rejects free or reused slots`() throws {
            let probe = Probe()
            var s = try Slots<Item>(slotCapacity: typedCount(4))
            let h = s.insert(Item(1, in: probe))

            #expect(s.handle(at: Index<Item>(Ordinal(UInt(h.index)))) == h)

            #expect(s.handle(at: Index<Item>(Ordinal(UInt(h.index + 1)))) == nil)

            _ = s.remove(h)
            #expect(s.handle(at: Index<Item>(Ordinal(UInt(h.index)))) == nil)
            let h2 = s.insert(Item(2, in: probe))
            let decoded = s.handle(at: Index<Item>(Ordinal(UInt(h2.index))))
            #expect(decoded == h2)
            #expect(decoded != h)
        }
    }
#endif
