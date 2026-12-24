#if Memory
    import Cardinal
    import Ordinal
    import Store
    import Index
    import Memory
    import Memory_Small
    import Storage
    import Tagged
    import Testing

    private typealias DenseStorage<Element: ~Copyable> =
        Storage<Memory.Allocator<Memory.Small<0>>>.Contiguous<Element>

    private final class Item: @unchecked Sendable {
        let id: Int
        var value: Int
        init(_ id: Int, value: Int = 0) {
            self.id = id
            self.value = value
        }
        deinit { Probe.recordDestroy(id) }
    }

    extension Item {
        func bump() { value += 1 }
    }

    private enum Probe {}

    extension Probe {
        // SAFETY: only the serialized suites of this file touch the probe, one test at a time.
        nonisolated(unsafe) static var _destroyed: [Int] = []
        static func reset() { unsafe _destroyed = [] }
        static func recordDestroy(_ id: Int) { unsafe _destroyed.append(id) }
        static var destroyed: [Int] { unsafe _destroyed }
        static var destroyedSorted: [Int] { unsafe _destroyed.sorted() }
    }

    enum `Storage.Contiguous Tests` {}

    extension `Storage.Contiguous Tests` {
        @Suite(.serialized)
        struct `Storage Contiguous Tests` {

            @Test
            func `near-limit capacity throws typed overflow instead of trapping`() {

                let nearLimit = Tagged<Int64, Cardinal>(UInt(Int.max))
                #expect(throws: DenseStorage<Int>.Error.overflow(capacity: Int.max, stride: 8)) {
                    _ = try DenseStorage<Int64>(minimumCapacity: nearLimit)
                }
            }

            @Test
            func `capacity above Int max throws typed overflow`() {
                let aboveIntMax = Tagged<Int64, Cardinal>(UInt(Int.max) + 1)
                #expect(throws: DenseStorage<Int>.Error.self) {
                    _ = try DenseStorage<Int64>(minimumCapacity: aboveIntMax)
                }
            }

            @Test
            func `throwing creation succeeds for a valid capacity`() throws {
                let s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(4))
                let cap = s.capacity
                #expect(cap == Tagged<Int, Cardinal>(4))
            }

            @Test(.timeLimit(.minutes(1)))
            func `create traps on byte-count overflow instead of overflowing arithmetic`() async {
                await #expect(processExitsWith: .failure) {
                    _ = DenseStorage<Int64>.create(
                        minimumCapacity: Tagged<Int64, Cardinal>(UInt(Int.max))
                    )
                }
            }

            @Test(arguments: [(0, 2), (2, 0), (1, 1), (0, 3)])
            func `an overlapping move of a run keeps its order and ends no element`(source: Int, destination: Int) {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: 6)
                let from = Index<Item>(Ordinal(UInt(source)))
                let to = Index<Item>(Ordinal(UInt(destination)))
                for id in 0..<3 { s.initialize(at: Index<Item>(Ordinal(UInt(source + id))), to: Item(id)) }
                s.moveInitialize(from: from, to: to, count: 3)
                s.moveInitialize(from: to, to: from, count: .zero)
                #expect(Probe.destroyed.isEmpty)
                for id in 0..<3 {
                    let moved = s.move(at: Index<Item>(Ordinal(UInt(destination + id))))
                    #expect(moved.id == id)
                }
            }

            @Test
            func `initialize subscript mutate move`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(7, value: 70))
                let v0 = s[0].value
                #expect(v0 == 70)
                s[0].bump()
                let v0b = s[0].value
                #expect(v0b == 71)
                let moved = s.move(at: 0)
                let mv = moved.value
                let dEmpty = Probe.destroyed.isEmpty
                #expect(mv == 71)
                #expect(dEmpty)
                _ = consume moved
                let dAfter = Probe.destroyed
                #expect(dAfter == [7])
            }

            @Test
            func `span projects the first count slots`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10))
                s.initialize(at: 1, to: Item(2, value: 20))
                s.initialize(at: 2, to: Item(3, value: 30))
                do {
                    let sp = s.span(count: Tagged<Item, Cardinal>(3))
                    let spc = sp.count
                    let v0 = sp[0].value
                    let v2 = sp[2].value
                    #expect(spc == 3)
                    #expect(v0 == 10)
                    #expect(v2 == 30)
                }
                s.deinitialize(range: 0..<3)
            }

            @Test
            func `mutable span mutates in place`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10))
                s.initialize(at: 1, to: Item(2, value: 20))
                do {
                    let ms = s.mutableSpan(count: Tagged<Item, Cardinal>(2))
                    ms[0].value = 111
                    ms[1].bump()
                }
                let v0 = s[0].value
                let v1 = s[1].value
                #expect(v0 == 111)
                #expect(v1 == 21)
                s.deinitialize(range: 0..<2)
            }

            @Test
            func `edit commits the count the output ends with`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                var count: Tagged<Item, Cardinal> = .zero
                s.edit(count: &count) { output in
                    output.append(Item(1, value: 100))
                    output.append(Item(2, value: 200))
                }
                let v0 = s[0].value
                let v1 = s[1].value
                #expect(count == Tagged<Item, Cardinal>(2))
                #expect(v0 == 100)
                #expect(v1 == 200)
                s.edit(count: &count) { output in
                    _ = output.removeLast()
                }
                #expect(count == Tagged<Item, Cardinal>(1))
                #expect(Probe.destroyed == [2])
                s.deinitialize(range: 0..<1)
            }

            @Test
            func `append adding capacity windows the tail exactly`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10))
                var count: Tagged<Item, Cardinal> = .one
                var seenCapacity = -1
                var seenIsFull = false
                s.append(count: &count, addingCapacity: Tagged<Item, Cardinal>(2)) { span in
                    seenCapacity = span.capacity
                    span.append(Item(2, value: 20))
                    span.append(Item(3, value: 30))
                    seenIsFull = span.isFull
                }
                let v1 = s[1].value
                let v2 = s[2].value
                #expect(seenCapacity == 2)
                #expect(seenIsFull)
                #expect(count == Tagged<Item, Cardinal>(3))
                #expect(v1 == 20)
                #expect(v2 == 30)

                var zeroCapacity = -1
                var zeroIsFull = false
                s.append(count: &count, addingCapacity: .zero) { span in
                    zeroCapacity = span.capacity
                    zeroIsFull = span.isFull
                }
                #expect(zeroCapacity == 0)
                #expect(zeroIsFull)
                #expect(count == Tagged<Item, Cardinal>(3))
                s.deinitialize(range: 0..<3)
            }

            @Test
            func `append adding capacity commits partial appends on throw`() {
                Probe.reset()
                enum Deliberate: Swift::Error { case thrown }
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                var count: Tagged<Item, Cardinal> = .zero
                var didThrow = false
                do {
                    try s.append(
                        count: &count,
                        addingCapacity: Tagged<Item, Cardinal>(3)
                    ) { span throws(Deliberate) in
                        span.append(Item(1, value: 10))
                        throw Deliberate.thrown
                    }
                } catch {
                    didThrow = true
                }
                let v0 = s[0].value
                #expect(didThrow)
                #expect(count == Tagged<Item, Cardinal>(1))
                #expect(v0 == 10)
                s.deinitialize(range: 0..<1)
            }

            @Test
            func `deinitialize range destroys each element of any range once`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(8))
                for id in 1...5 {
                    s.initialize(at: Index<Item>(_unchecked: Ordinal(UInt(id - 1))), to: Item(id))
                }

                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(1))..<Index<Item>(_unchecked: Ordinal(3)))

                #expect(Probe.destroyedSorted == [2, 3])
                let first = s[0].id
                let fourth = s[3].id
                #expect(first == 1)
                #expect(fourth == 4)

                s.deinitialize(at: 0)
                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(3))..<Index<Item>(_unchecked: Ordinal(5)))
                #expect(Probe.destroyedSorted == [1, 2, 3, 4, 5])
            }

            @Test
            func `deinitialize of an empty range destroys nothing`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1))

                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(1))..<Index<Item>(_unchecked: Ordinal(1)))

                #expect(Probe.destroyed == [])
                _ = s.move(at: 0)
            }

            @Test
            func `fill shares one element among every slot`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(3))

                s.fill(with: Item(1))

                let sharesOneElement = s[0] === s[1] && s[1] === s[2]
                #expect(sharesOneElement)
                #expect(Probe.destroyed == [])
                s.deinitialize(range: 0..<3)
                #expect(Probe.destroyed == [1])
            }

            @Test
            func `fill writes the element into every slot`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(5))

                s.fill(with: 7)

                let values = [s[0], s[1], s[2], s[3], s[4]]
                #expect(values == [7, 7, 7, 7, 7])
            }

            @Test
            func `copy to another storage copies the leading slots and leaves the source whole`() {
                Probe.reset()
                var source = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                source.initialize(at: 0, to: Item(1))
                source.initialize(at: 1, to: Item(2))
                source.initialize(at: 2, to: Item(3))
                var destination = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(8))

                source.copy(to: &destination, count: 2)

                let ids = [destination[0].id, destination[1].id]
                #expect(ids == [1, 2])
                let sharesTheElements = destination[0] === source[0] && destination[1] === source[1]
                #expect(sharesTheElements)
                destination.deinitialize(range: 0..<2)
                #expect(Probe.destroyed == [])
                source.deinitialize(range: 0..<3)
                #expect(Probe.destroyedSorted == [1, 2, 3])
            }

            @Test
            func `move to another storage carries the leading slots across`() {
                Probe.reset()
                var destination = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(8))
                do {
                    var source = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                    source.initialize(at: 0, to: Item(1))
                    source.initialize(at: 1, to: Item(2))
                    source.initialize(at: 2, to: Item(3))

                    source.move(to: &destination, count: 3)
                }
                #expect(Probe.destroyed == [])
                let ids = [destination[0].id, destination[1].id, destination[2].id]
                #expect(ids == [1, 2, 3])
                destination.deinitialize(range: 0..<3)
                #expect(Probe.destroyedSorted == [1, 2, 3])
            }

            @Test
            func `teardown destroys no element, as the storage keeps no ledger`() {
                Probe.reset()
                let item = Item(1)
                do {
                    var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(2))
                    s.initialize(at: 0, to: item)
                    s.initialize(at: 1, to: item)
                    s.deinitialize(at: 1)
                }
                #expect(Probe.destroyed == [])
                #expect(item.id == 1)
            }

            @Test
            func `copy deep copies the ranges of the ledger it is given`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(6))
                for i in (0..<6) {
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(UInt(i))), to: i)
                }
                let wrapped = Store.Initialization<Int>.two(
                    first: Index<Int>(_unchecked: Ordinal(4))..<Index<Int>(_unchecked: Ordinal(6)),
                    second: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(2))
                )
                var dup = s.copy(wrapped)
                s[Index<Int>(_unchecked: Ordinal(0))] = 99
                let dup4 = dup[Index<Int>(_unchecked: Ordinal(4))]
                let dup5 = dup[Index<Int>(_unchecked: Ordinal(5))]
                let dup0 = dup[Index<Int>(_unchecked: Ordinal(0))]
                let dup1 = dup[Index<Int>(_unchecked: Ordinal(1))]
                #expect(dup4 == 4)
                #expect(dup5 == 5)
                #expect(dup0 == 0)
                #expect(dup1 == 1)
                dup.deinitialize(range: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(2)))
            }
        }
    }

    private struct MoveOnlyElement: ~Copyable, Sendable {
        let id: Int
        init(_ id: Int) { self.id = id }
    }

    private func requireSendable<T: Sendable & ~Copyable>(_ value: borrowing T) {}

    extension `Storage.Contiguous Tests` {
        @Suite
        struct `Storage Contiguous Sendable Tests` {

            @Test
            func `sendable admits move-only elements (W2-F1 regression)`() {
                let moveOnly = DenseStorage<MoveOnlyElement>.create(
                    minimumCapacity: Tagged<MoveOnlyElement, Cardinal>(1)
                )
                requireSendable(moveOnly)
                let copyable = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(1))
                requireSendable(copyable)
                #expect(Bool(true))
            }
        }
    }
    extension `Storage.Contiguous Tests` {
        @Suite
        struct `Storage Contiguous Precondition Tests` {

            @Test(.timeLimit(.minutes(1)))
            func `subscript traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    let s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s[Index<Int>(_unchecked: Ordinal(2))]
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `initialize traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(2)), to: 1)
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `move traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s.move(at: Index<Int>(_unchecked: Ordinal(2)))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `span with a count beyond the capacity traps`() async {
                await #expect(processExitsWith: .failure) {
                    let s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s.span(count: Tagged<Int, Cardinal>(3)).count
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `mutable span with a count beyond the capacity traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s.mutableSpan(count: Tagged<Int, Cardinal>(3)).count
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `deinitialize range traps on a range outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.deinitialize(range: Index<Int>(_unchecked: Ordinal(2))..<Index<Int>(_unchecked: Ordinal(4)))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `copy to a storage too small for the count traps`() async {
                await #expect(processExitsWith: .failure) {
                    var source = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                    source.fill(with: 7)
                    var destination = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    source.copy(to: &destination, count: Tagged<Int, Cardinal>(3))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `move to a storage too small for the count traps`() async {
                await #expect(processExitsWith: .failure) {
                    var source = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                    source.fill(with: 7)
                    var destination = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    source.move(to: &destination, count: Tagged<Int, Cardinal>(3))
                }
            }
        }
    }
    extension `Storage.Contiguous Tests` {
        @Suite
        struct `Storage Contiguous Slot Number Tests` {

            @Test
            func `the last slot within the capacity is reachable`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                s.initialize(at: 0, to: 10)
                s.initialize(at: 1, to: 11)
                let last = s[Index<Int>(_unchecked: Ordinal(1))]
                #expect(last == 11)
            }

            @Test
            func `the capacity is the whole slots the region holds`() {
                let allocation = Memory.Allocator(Memory.Heap(byteCount: 20, alignment: .`8`))
                let storage = Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Int>(allocation: allocation)
                #expect(storage.capacity == Tagged<Int, Cardinal>(2))
            }

            @Test
            func `storage without capacity holds one slot address for every instance`() {
                let first = Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Int>.create(
                    minimumCapacity: Tagged<Int, Cardinal>(0)
                )
                let second = Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Int>.create(
                    minimumCapacity: Tagged<Int, Cardinal>(0)
                )
                let firstSlot = first.span(count: 0).withUnsafeBufferPointer { UInt(bitPattern: $0.baseAddress) }
                let secondSlot = second.span(count: 0).withUnsafeBufferPointer { UInt(bitPattern: $0.baseAddress) }
                #expect(firstSlot != 0)
                #expect(firstSlot == secondSlot)
            }

            @Test(.timeLimit(.minutes(1)))
            func `subscript traps on a slot number too large for a signed integer`() async {
                await #expect(processExitsWith: .failure) {
                    let s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s[Index<Int>(_unchecked: Ordinal(UInt.max))]
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `a storage without capacity traps on its first slot`() async {
                await #expect(processExitsWith: .failure) {
                    let s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(0))
                    _ = s[Index<Int>(_unchecked: Ordinal(0))]
                }
            }
        }
    }
    private func deinitializeThroughTheProtocol<S: Store.`Protocol` & ~Copyable>(
        _ store: inout S,
        range: Swift::Range<Index<S.Element>>
    ) {
        store.deinitialize(range: range)
    }

    private func spanThroughTheProtocol<S: Store.Contiguous.`Protocol` & ~Copyable>(
        _ store: borrowing S,
        count: Index<S.Element>.Count
    ) -> Int {
        store.span(count: count).count
    }

    extension `Storage.Contiguous Tests` {
        @Suite(.serialized)
        struct `Storage Contiguous Protocol Dispatch Tests` {

            @Test
            func `generic code deinitializes a range that is not the tail`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                for id in 1...4 {
                    s.initialize(at: Index<Item>(_unchecked: Ordinal(UInt(id - 1))), to: Item(id))
                }

                deinitializeThroughTheProtocol(
                    &s,
                    range: Index<Item>(_unchecked: Ordinal(0))..<Index<Item>(_unchecked: Ordinal(2))
                )

                #expect(Probe.destroyedSorted == [1, 2])
                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(2))..<Index<Item>(_unchecked: Ordinal(4)))
            }

            @Test
            func `generic code reads the span of the first count slots`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                s.fill(with: 1)
                #expect(spanThroughTheProtocol(s, count: Tagged<Int, Cardinal>(3)) == 3)
            }
        }
    }
#endif
