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
                let empty = s.isEmpty
                #expect(cap == Tagged<Int, Cardinal>(4))
                #expect(empty)
            }

            @Test
            func `create traps on byte-count overflow instead of overflowing arithmetic`() async {
                await #expect(processExitsWith: .failure) {
                    _ = DenseStorage<Int64>.create(
                        minimumCapacity: Tagged<Int64, Cardinal>(UInt(Int.max))
                    )
                }
            }

            @Test
            func `create reports capacity count empty`() {
                Probe.reset()
                let s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                let cap = s.capacity
                let cnt = s.count
                let empty = s.isEmpty
                #expect(cap == Tagged<Int, Cardinal>(4))
                #expect(cnt == .zero)
                #expect(empty)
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
                let cnt = s.count
                #expect(cnt == Tagged<Item, Cardinal>(1))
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
            func `span projects initialized prefix`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10))
                s.initialize(at: 1, to: Item(2, value: 20))
                s.initialize(at: 2, to: Item(3, value: 30))
                let sp = s.span
                let spc = sp.count
                let v0 = sp[0].value
                let v2 = sp[2].value
                #expect(spc == 3)
                #expect(v0 == 10)
                #expect(v2 == 30)
            }

            @Test
            func `mutable span mutates in place`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10))
                s.initialize(at: 1, to: Item(2, value: 20))
                do {
                    let ms = s.mutableSpan
                    ms[0].value = 111
                    ms[1].bump()
                }
                let v0 = s[0].value
                let v1 = s[1].value
                #expect(v0 == 111)
                #expect(v1 == 21)
            }

            @Test
            func `output append commits ledger`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.output.append(Item(1, value: 100))
                s.output.append(Item(2, value: 200))
                let cnt = s.count
                let v0 = s[0].value
                let v1 = s[1].value
                #expect(cnt == Tagged<Item, Cardinal>(2))
                #expect(v0 == 100)
                #expect(v1 == 200)
            }

            @Test
            func `append adding capacity windows the tail exactly`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10))
                var seenCapacity = -1
                var seenIsFull = false
                s.append(addingCapacity: Tagged<Item, Cardinal>(2)) { span in
                    seenCapacity = span.capacity
                    span.append(Item(2, value: 20))
                    span.append(Item(3, value: 30))
                    seenIsFull = span.isFull
                }
                let cnt = s.count
                let v1 = s[1].value
                let v2 = s[2].value
                #expect(seenCapacity == 2)
                #expect(seenIsFull)
                #expect(cnt == Tagged<Item, Cardinal>(3))
                #expect(v1 == 20)
                #expect(v2 == 30)

                var zeroCapacity = -1
                var zeroIsFull = false
                s.append(addingCapacity: .zero) { span in
                    zeroCapacity = span.capacity
                    zeroIsFull = span.isFull
                }
                let cntAfterZero = s.count
                #expect(zeroCapacity == 0)
                #expect(zeroIsFull)
                #expect(cntAfterZero == Tagged<Item, Cardinal>(3))
            }

            @Test
            func `append adding capacity commits partial appends on throw`() {
                Probe.reset()
                enum Deliberate: Swift::Error { case thrown }
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                var didThrow = false
                do {
                    try s.append(
                        addingCapacity: Tagged<Item, Cardinal>(3)
                    ) { span throws(Deliberate) in
                        span.append(Item(1, value: 10))
                        throw Deliberate.thrown
                    }
                } catch {
                    didThrow = true
                }
                let cnt = s.count
                let v0 = s[0].value
                #expect(didThrow)
                #expect(cnt == Tagged<Item, Cardinal>(1))
                #expect(v0 == 10)
            }

            @Test
            func `deinitialize range destroys each element of the tail once and shortens the ledger`() {
                Probe.reset()
                do {
                    var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(8))
                    s.initialize(at: 0, to: Item(1))
                    s.initialize(at: 1, to: Item(2))
                    s.initialize(at: 2, to: Item(3))
                    s.initialize(at: 3, to: Item(4))
                    s.initialize(at: 4, to: Item(5))

                    s.deinitialize(range: Index<Item>(_unchecked: Ordinal(2))..<Index<Item>(_unchecked: Ordinal(5)))

                    let destroyedByRange = Probe.destroyedSorted
                    #expect(destroyedByRange == [3, 4, 5])
                    let count = s.count
                    #expect(count == Tagged<Item, Cardinal>(2))
                    let ledger = s.initialization
                    #expect(ledger == .linear(count: 2))
                    let first = s[0].id
                    let second = s[1].id
                    #expect(first == 1)
                    #expect(second == 2)
                }
                let destroyedInAll = Probe.destroyedSorted
                #expect(destroyedInAll == [1, 2, 3, 4, 5])
            }

            @Test
            func `deinitialize range over the whole prefix leaves the storage vacant and reusable`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1))
                s.initialize(at: 1, to: Item(2))

                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(0))..<Index<Item>(_unchecked: Ordinal(2)))

                let destroyed = Probe.destroyedSorted
                #expect(destroyed == [1, 2])
                let isEmpty = s.isEmpty
                #expect(isEmpty)

                s.initialize(at: 0, to: Item(3))
                let count = s.count
                #expect(count == Tagged<Item, Cardinal>(1))
                _ = s.move(at: 0)
            }

            @Test
            func `deinitialize of an empty range destroys nothing`() {
                Probe.reset()
                var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1))

                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(1))..<Index<Item>(_unchecked: Ordinal(1)))

                let destroyed = Probe.destroyed
                #expect(destroyed == [])
                let count = s.count
                #expect(count == Tagged<Item, Cardinal>(1))
                _ = s.move(at: 0)
            }

            @Test
            func `fill shares one element among every slot and destroys it once`() {
                Probe.reset()
                do {
                    var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(3))

                    s.fill(with: Item(1))

                    let ledger = s.initialization
                    #expect(ledger == .linear(count: 3))
                    let sharesOneElement = s[0] === s[1] && s[1] === s[2]
                    #expect(sharesOneElement)
                    let destroyedByFilling = Probe.destroyed
                    #expect(destroyedByFilling == [])
                }
                let destroyedInAll = Probe.destroyed
                #expect(destroyedInAll == [1])
            }

            @Test
            func `fill writes the element into every slot of a vacant storage`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(5))

                s.fill(with: 7)

                let ledger = s.initialization
                #expect(ledger == .linear(count: 5))
                let values = [s[0], s[1], s[2], s[3], s[4]]
                #expect(values == [7, 7, 7, 7, 7])
            }

            @Test
            func `fill of a storage without capacity writes nothing`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(0))

                s.fill(with: 7)

                let isEmpty = s.isEmpty
                #expect(isEmpty)
            }

            @Test
            func `copy to another storage copies the leading slots and leaves the source whole`() {
                Probe.reset()
                do {
                    var source = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                    source.initialize(at: 0, to: Item(1))
                    source.initialize(at: 1, to: Item(2))
                    source.initialize(at: 2, to: Item(3))
                    do {
                        var destination = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(8))

                        source.copy(to: &destination, count: 2)

                        let ledger = destination.initialization
                        #expect(ledger == .linear(count: 2))
                        let ids = [destination[0].id, destination[1].id]
                        #expect(ids == [1, 2])
                        let sharesTheElements = destination[0] === source[0] && destination[1] === source[1]
                        #expect(sharesTheElements)
                    }
                    let destroyedWithTheCopy = Probe.destroyed
                    #expect(destroyedWithTheCopy == [])
                    let sourceLedger = source.initialization
                    #expect(sourceLedger == .linear(count: 3))
                }
                let destroyedInAll = Probe.destroyedSorted
                #expect(destroyedInAll == [1, 2, 3])
            }

            @Test
            func `move to another storage carries the leading slots across and leaves the source vacant`() {
                Probe.reset()
                do {
                    var destination = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(8))
                    do {
                        var source = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(4))
                        source.initialize(at: 0, to: Item(1))
                        source.initialize(at: 1, to: Item(2))
                        source.initialize(at: 2, to: Item(3))

                        source.move(to: &destination, count: 3)

                        let sourceIsEmpty = source.isEmpty
                        #expect(sourceIsEmpty)
                    }
                    let destroyedWithTheSource = Probe.destroyed
                    #expect(destroyedWithTheSource == [])
                    let ledger = destination.initialization
                    #expect(ledger == .linear(count: 3))
                    let ids = [destination[0].id, destination[1].id, destination[2].id]
                    #expect(ids == [1, 2, 3])
                }
                let destroyedInAll = Probe.destroyedSorted
                #expect(destroyedInAll == [1, 2, 3])
            }

            @Test
            func `teardown destroys live prefix once`() {
                Probe.reset()
                do {
                    var s = DenseStorage<Item>.create(minimumCapacity: Tagged<Item, Cardinal>(8))
                    s.initialize(at: 0, to: Item(1))
                    s.initialize(at: 1, to: Item(2))
                    s.initialize(at: 2, to: Item(3))
                }
                let ds = Probe.destroyedSorted
                #expect(ds == [1, 2, 3])
            }

            @Test
            func
                `_isValidPrefixTailRemoval accepts only the tail on a prefix-shaped ledger (F-004 regression)`()
            {

                Probe.reset()
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                s.initialize(at: 0, to: 10)
                s.initialize(at: 1, to: 11)
                s.initialize(at: 2, to: 12)

                let tail = Index<Int>(_unchecked: Ordinal(2))..<Index<Int>(_unchecked: Ordinal(3))
                let notTail0 = Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(1))
                let notTail1 = Index<Int>(_unchecked: Ordinal(1))..<Index<Int>(_unchecked: Ordinal(2))
                let tailIsValid = s._isValidPrefixTailRemoval(range: tail)
                let notTail0IsValid = s._isValidPrefixTailRemoval(range: notTail0)
                let notTail1IsValid = s._isValidPrefixTailRemoval(range: notTail1)
                #expect(tailIsValid)
                #expect(!notTail0IsValid)
                #expect(!notTail1IsValid)

                s.initialization = .two(
                    first: Index<Int>(_unchecked: Ordinal(2))..<Index<Int>(_unchecked: Ordinal(3)),
                    second: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(1))
                )
                let notTail0IsValidWhenWrapped = s._isValidPrefixTailRemoval(range: notTail0)
                #expect(notTail0IsValidWhenWrapped)

                s.initialization = .linear(count: 3)
                _ = s.move(at: 2)
                _ = s.move(at: 1)
                _ = s.move(at: 0)
            }

            @Test
            func `copy deep copies live prefix`() {
                Probe.reset()
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                s.initialize(at: 0, to: 7)
                s.initialize(at: 1, to: 8)
                let dup = s.copy()
                s[0] = 99
                let dup0 = dup[0]
                let dup1 = dup[1]
                let dupCount = dup.count
                let src0 = s[0]
                #expect(dup0 == 7)
                #expect(dup1 == 8)
                #expect(dupCount == Tagged<Int, Cardinal>(2))
                #expect(src0 == 99)
            }

            @Test
            func
                `copy preserves a non-prefix ledger shape (F-002 regression: Buffer.Ring-style wrapped occupancy)`()
            {

                Probe.reset()
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(6))
                for i in (0..<6) {
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(UInt(i))), to: i)
                }
                let wrapped = Store.Initialization<Int>.two(
                    first: Index<Int>(_unchecked: Ordinal(4))..<Index<Int>(_unchecked: Ordinal(6)),
                    second: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(2))
                )
                s.initialization = wrapped
                let dup = s.copy()
                let dupInitialization = dup.initialization
                let dupCount = dup.count
                #expect(dupInitialization == wrapped)
                #expect(dupCount == Tagged<Int, Cardinal>(4))
                let dup4 = dup[Index<Int>(_unchecked: Ordinal(4))]
                let dup5 = dup[Index<Int>(_unchecked: Ordinal(5))]
                let dup0 = dup[Index<Int>(_unchecked: Ordinal(0))]
                let dup1 = dup[Index<Int>(_unchecked: Ordinal(1))]
                #expect(dup4 == 4)
                #expect(dup5 == 5)
                #expect(dup0 == 0)
                #expect(dup1 == 1)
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

            @Test
            func `subscript traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    let s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s[Index<Int>(_unchecked: Ordinal(2))]
                }
            }

            @Test
            func `initialize traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(2)), to: 1)
                }
            }

            @Test
            func `move traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.initialization = .linear(count: 2)
                    _ = s.move(at: Index<Int>(_unchecked: Ordinal(2)))
                }
            }

            @Test
            func `mutable span with a count beyond the capacity traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s.mutableSpan(count: Tagged<Int, Cardinal>(3)).count
                }
            }

            @Test
            func `deinitialize range traps on a range outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.initialization = .linear(count: 4)
                    s.deinitialize(range: Index<Int>(_unchecked: Ordinal(2))..<Index<Int>(_unchecked: Ordinal(4)))
                }
            }

            @Test
            func `fill traps on a storage that is not vacant`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.initialize(at: 0, to: 1)
                    s.fill(with: 7)
                }
            }

            @Test
            func `copy to a storage too small for the count traps`() async {
                await #expect(processExitsWith: .failure) {
                    var source = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                    source.fill(with: 7)
                    var destination = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    source.copy(to: &destination, count: Tagged<Int, Cardinal>(3))
                    destination.initialization = .empty
                }
            }

            @Test
            func `move to a storage too small for the count traps`() async {
                await #expect(processExitsWith: .failure) {
                    var source = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                    source.fill(with: 7)
                    var destination = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    source.move(to: &destination, count: Tagged<Int, Cardinal>(3))
                    destination.initialization = .empty
                }
            }

            @Test
            func `span traps on a wrapped ledger`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                    s.initialize(at: 0, to: 0)
                    s.initialize(at: 1, to: 1)
                    s.initialize(at: 2, to: 2)
                    s.initialize(at: 3, to: 3)
                    s.initialization = .two(
                        first: Index<Int>(_unchecked: Ordinal(3))..<Index<Int>(_unchecked: Ordinal(4)),
                        second: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(1))
                    )
                    _ = s.span.count
                }
            }

            @Test
            func `deinitialize traps on a slot that is not the ledger's tail`() async {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                    s.initialize(at: 0, to: 0)
                    s.initialize(at: 1, to: 1)
                    s.deinitialize(at: 0)
                }
            }
        }
    }
    extension `Storage.Contiguous Tests` {
        @Suite
        struct `Storage Contiguous Ledger Step Tests` {

            @Test
            func `each initialize adds one slot to the ledger and each move takes one away`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(5))
                var grown: [Store.Initialization<Int>] = []
                for slot in (0..<5) {
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(UInt(slot))), to: slot)
                    grown.append(s.initialization)
                }
                #expect(grown == (1...5).map { .linear(count: Tagged<Int, Cardinal>(UInt($0))) })

                var shrunk: [Store.Initialization<Int>] = []
                var moved: [Int] = []
                for slot in (0..<5).reversed() {
                    moved.append(s.move(at: Index<Int>(_unchecked: Ordinal(UInt(slot)))))
                    shrunk.append(s.initialization)
                }
                #expect(moved == [4, 3, 2, 1, 0])
                #expect(shrunk == (0..<5).reversed().map { .linear(count: Tagged<Int, Cardinal>(UInt($0))) })
                #expect(s.initialization == .empty)
            }

            @Test
            func `a move out of a storage whose ledger is empty leaves the ledger empty`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                s.initialize(at: 0, to: 9)
                s.initialization = .empty

                let moved = s.move(at: 0)

                #expect(moved == 9)
                #expect(s.initialization == .empty)
            }

            @Test
            func `initialize on a ledger of two ranges counts the slots of both`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                s.initialize(at: 0, to: 0)
                s.initialize(at: 1, to: 1)
                s.initialize(at: 2, to: 2)
                s.initialization = .two(
                    first: Index<Int>(_unchecked: Ordinal(2))..<Index<Int>(_unchecked: Ordinal(3)),
                    second: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(1))
                )

                s.initialize(at: 1, to: 1)

                #expect(s.initialization == .linear(count: Tagged<Int, Cardinal>(3)))
            }

            @Test
            func `a move on a ledger whose range does not start at the first slot counts only that range`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                for slot in (0..<4) {
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(UInt(slot))), to: slot)
                }
                s.initialization = .one(Index<Int>(_unchecked: Ordinal(2))..<Index<Int>(_unchecked: Ordinal(4)))

                _ = s.move(at: 3)

                #expect(s.initialization == .linear(count: Tagged<Int, Cardinal>(1)))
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
            func `subscript traps on a slot number too large for a signed integer`() async {
                await #expect(processExitsWith: .failure) {
                    let s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s[Index<Int>(_unchecked: Ordinal(UInt.max))]
                }
            }

            @Test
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

    extension `Storage.Contiguous Tests` {
        @Suite
        struct `Storage Contiguous Protocol Dispatch Tests` {

            @Test
            func `generic code deinitializing the ledger's tail empties those slots and shortens the ledger`() {
                var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                for slot in (0..<4) {
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(UInt(slot))), to: slot)
                }

                deinitializeThroughTheProtocol(
                    &s,
                    range: Index<Int>(_unchecked: Ordinal(1))..<Index<Int>(_unchecked: Ordinal(4))
                )

                #expect(s.initialization == .linear(count: Tagged<Int, Cardinal>(1)))
            }

            @Test
            func `generic code reaches the storage's own range deinitialization, which traps on a range that is not the tail`()
                async
            {
                await #expect(processExitsWith: .failure) {
                    var s = DenseStorage<Int>.create(minimumCapacity: Tagged<Int, Cardinal>(4))
                    for slot in (0..<4) {
                        s.initialize(at: Index<Int>(_unchecked: Ordinal(UInt(slot))), to: slot)
                    }
                    deinitializeThroughTheProtocol(
                        &s,
                        range: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(2))
                    )
                }
            }
        }
    }
#endif
