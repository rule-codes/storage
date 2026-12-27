#if Generational
    import Ordinal
    import Memory
    import Store
    import Cardinal
    import Index
    import Storage
    import Tagged
    import Testing

    private typealias Slots<E: ~Copyable> =
        Storage<Memory.Allocator<Memory.Heap>.Pool>.Generational<E>

    enum `Storage.Generational Seam Tests` {}

    extension `Storage.Generational Seam Tests` {
        @Suite
        struct `Generational Seam Law Tests` {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
            @Suite struct Integration {}

            @Test
            func `the generational column obeys the seam ledger laws`() throws {
                var storage = try Slots<Int>(slotCapacity: typedCount(4))
                let capacity = storage.capacity

                #expect(storage.count == typedCount(0))
                storage.initialize(at: typedIndex(0), to: 10)
                #expect(storage.count == typedCount(1))
                storage.initialize(at: typedIndex(1), to: 20)
                #expect(storage.count == typedCount(2))

                storage[typedIndex(0)] = 30
                #expect(storage.count == typedCount(2))
                #expect(storage.move(at: typedIndex(1)) == 20)
                #expect(storage.count == typedCount(1))
                #expect(storage.move(at: typedIndex(0)) == 30)
                #expect(storage.count == typedCount(0))
                #expect(storage.capacity == capacity)
            }

            @Test
            func `a fresh pool hands out slots densely (the initialize domain)`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(4))
                let h0 = s.insert(10)
                let h1 = s.insert(20)
                let h2 = s.insert(30)
                #expect(h0.index == 0)
                #expect(h1.index == 1)
                #expect(h2.index == 2)
            }
        }
    }

    extension `Storage.Generational Seam Tests` {
        @Suite
        struct `Generational Seam Tests` {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
            @Suite struct Integration {}

            @Test
            func `positional move vacates the slot and stales outstanding handles`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(4))
                let h0 = s.insert(7)
                let h1 = s.insert(8)
                let moved = s.move(at: typedIndex(0))
                #expect(moved == 7)
                let staleGone = s.contains(h0)
                #expect(!staleGone)
                let live = s.contains(h1)
                #expect(live)
                let n = s.count
                #expect(n == typedCount(1))
                let read = s[typedIndex(1)]
                #expect(read == 8)
            }

            @Test
            func `removeAll drains every occupied slot and stales all handles`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(4))
                let h0 = s.insert(1)
                _ = s.insert(2)
                s.removeAll()
                let isEmpty = s.isEmpty
                #expect(isEmpty)
                let gone = s.contains(h0)
                #expect(!gone)
                let h = s.insert(9)
                let live = s.contains(h)
                #expect(live)
            }
        }
    }

    extension `Storage.Generational Seam Tests` {
        @Suite
        struct `Generational Clone Tests` {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
            @Suite struct Integration {}

            @Test
            func `clone preserves indices, occupancy, AND generations — live and stale alike`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(4))
                let h0 = s.insert(10)
                let h1 = s.insert(20)
                _ = s.remove(h0)
                let h2 = s.insert(30)
                let copy = s.clone()
                let liveSurvives = copy.contains(h1) && copy.contains(h2)
                #expect(liveSurvives)
                let staleStaysStale = copy.contains(h0)
                #expect(!staleStaysStale)
                let v1 = copy[h1]
                let v2 = copy[h2]
                #expect(v1 == 20)
                #expect(v2 == 30)
                let n = copy.count
                #expect(n == s.count)
            }

            @Test
            func `the clone's pool state matches occupancy (inserts go to genuinely-free slots)`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(3))
                let h0 = s.insert(1)
                _ = s.insert(2)
                _ = s.remove(h0)
                var copy = s.clone()
                let hA = copy.insert(7)
                let hB = copy.insert(8)
                let freshLive = copy.contains(hA) && copy.contains(hB)
                #expect(freshLive)
                let n = copy.count
                #expect(n == typedCount(3))
                let survivor = copy[typedIndex(1)]
                #expect(survivor == 2)
            }
        }
    }
    extension `Storage.Generational Seam Tests` {
        @Suite
        struct `Generational Trap Tests` {

            @Test(.timeLimit(.minutes(1)))
            func `insert traps when every slot is full`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try Slots<Int>(slotCapacity: typedCount(2))
                    _ = s.insert(1)
                    _ = s.insert(2)
                    _ = s.insert(3)
                }
            }

            @Test(arguments: [0, UInt(Int.max) / 8 + 1, UInt(Int.max) + 1, UInt.max])
            func `a capacity of no slots or of more bytes than Int holds is refused`(capacity: UInt) {
                #expect(throws: Memory.Pool.Error.invalidCapacity) {
                    _ = try Slots<Int>(slotCapacity: Tagged<Int, Cardinal>(capacity))
                }
            }

            @Test
            func `a refused reserve leaves every element where it was`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(2))
                let handle = s.insert(7)
                #expect(throws: Memory.Pool.Error.invalidCapacity) {
                    try s.reserve(minimum: Tagged<Int, Cardinal>(UInt(Int.max)))
                }
                let read = s[handle]
                #expect(read == 7)
                #expect(s.capacity == typedCount(2))
            }

            @Test(.timeLimit(.minutes(1)))
            func `reading a vacant slot traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try Slots<Int>(slotCapacity: typedCount(2))
                    let stale = s.insert(1)
                    _ = s.remove(stale)
                    _ = s[typedIndex(0)]
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `writing a vacant slot traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try Slots<Int>(slotCapacity: typedCount(2))
                    let stale = s.insert(1)
                    _ = s.remove(stale)
                    s[typedIndex(0)] = 2
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `moving out of a vacant slot traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try Slots<Int>(slotCapacity: typedCount(2))
                    let stale = s.insert(1)
                    _ = s.remove(stale)
                    _ = s.move(at: typedIndex(0))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `reading through a stale handle traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try Slots<Int>(slotCapacity: typedCount(2))
                    let stale = s.insert(1)
                    _ = s.remove(stale)
                    _ = s.insert(2)
                    _ = s[stale]
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `writing through a stale handle traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try Slots<Int>(slotCapacity: typedCount(2))
                    let stale = s.insert(1)
                    _ = s.remove(stale)
                    _ = s.insert(2)
                    s[stale] = 3
                }
            }

            @Test
            func `a slot at or past the capacity has no handle`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(1))
                _ = s.insert(1)
                #expect(s.handle(at: typedIndex(1)) == nil)
                #expect(s.handle(at: Index<Int>(_unchecked: Ordinal(UInt.max))) == nil)
            }

            @Test
            func `a slot moved out of is free for the next element`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(2))
                _ = s.insert(1)
                _ = s.insert(2)
                _ = s.move(at: typedIndex(0))
                let handle = s.insert(3)
                #expect(handle.index == 0)
            }

            @Test
            func `reserve at the capacity keeps the order in which free slots are taken`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(3))
                let first = s.insert(1)
                let second = s.insert(2)
                _ = s.insert(3)
                _ = s.remove(first)
                _ = s.remove(second)
                try s.reserve(minimum: typedCount(3))
                let next = s.insert(4)
                #expect(next.index == 1)
            }

            @Test(.timeLimit(.minutes(1)))
            func `initialize traps at a slot other than the pool's next one`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try Slots<Int>(slotCapacity: typedCount(4))
                    s.initialize(at: typedIndex(2), to: 10)
                }
            }

            @Test
            func `initialize at the pool's next slot after a removal reuses that slot`() throws {
                var s = try Slots<Int>(slotCapacity: typedCount(4))
                _ = s.insert(1)
                let h1 = s.insert(2)
                _ = s.insert(3)
                _ = s.remove(h1)
                s.initialize(at: typedIndex(1), to: 20)
                let read = s[typedIndex(1)]
                #expect(read == 20)
            }
        }
    }
#endif
