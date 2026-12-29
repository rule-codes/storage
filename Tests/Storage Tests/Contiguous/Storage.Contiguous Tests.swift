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

    @safe
    private struct Unaddressed: Memory.Region {
        var base: Memory.Address { Memory.Address(_unchecked: Ordinal(0)) }
        var capacity: Memory.Address.Count { .zero }
        var pointer: UnsafeMutableRawPointer { unsafe UnsafeMutableRawPointer(unchecked: Memory.Address(_unchecked: Ordinal(64))) }
    }

    enum `Storage.Contiguous Tests` {}

    extension `Storage.Contiguous Tests` {
        @Suite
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
            func `the largest count whose bytes an Int holds is a capacity, and one more is refused`() throws {
                let most = UInt(Int.max) / 8
                #expect(try DenseStorage<Int64>.Capacity(Tagged(most)).count == Tagged(most))
                #expect(throws: DenseStorage<Int64>.Error.overflow(capacity: Int(most) + 1, stride: 8)) {
                    try DenseStorage<Int64>.Capacity(Tagged(most + 1))
                }
            }

            @Test
            func `clamping keeps a count that fits and cuts any other to the largest that does`() {
                let most = Tagged<Int64, Cardinal>(UInt(Int.max) / 8)
                #expect(DenseStorage<Int64>.Capacity(clamping: 5).count == 5)
                #expect(DenseStorage<Int64>.Capacity(clamping: most).count == most)
                #expect(DenseStorage<Int64>.Capacity(clamping: Tagged(UInt.max)).count == most)
            }

            @Test
            func `a checked capacity makes a storage without a throw`() throws {
                let storage = DenseStorage<Int>(minimumCapacity: try DenseStorage<Int>.Capacity(4))
                let capacity = storage.capacity
                #expect(capacity == 4)
            }

            @Test
            func `throwing creation succeeds for a valid capacity`() throws {
                let s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(4))
                let cap = s.capacity
                #expect(cap == Tagged<Int, Cardinal>(4))
            }

            @Test(arguments: [(0, 2), (2, 0), (1, 1), (0, 3)])
            func `an overlapping move of a run keeps its order and ends no element`(source: Int, destination: Int) throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: 6)
                let from = Index<Item>(Ordinal(UInt(source)))
                let to = Index<Item>(Ordinal(UInt(destination)))
                for id in 0..<3 { s.initialize(at: Index<Item>(Ordinal(UInt(source + id))), to: Item(id, in: probe)) }
                s.moveInitialize(from: from, to: to, count: 3)
                s.moveInitialize(from: to, to: from, count: .zero)
                #expect(probe.destroyed.isEmpty)
                for id in 0..<3 {
                    let moved = s.move(at: Index<Item>(Ordinal(UInt(destination + id))))
                    #expect(moved.id == id)
                }
            }

            @Test
            func `initialize subscript mutate move`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(7, value: 70, in: probe))
                let v0 = s[0].value
                #expect(v0 == 70)
                s[0].bump()
                let v0b = s[0].value
                #expect(v0b == 71)
                let moved = s.move(at: 0)
                let mv = moved.value
                let dEmpty = probe.destroyed.isEmpty
                #expect(mv == 71)
                #expect(dEmpty)
                _ = consume moved
                let dAfter = probe.destroyed
                #expect(dAfter == [7])
            }

            @Test
            func `a slot below a count is read, written and swapped, and no element ends`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: 4)
                s.initialize(at: 0, to: Item(1, in: probe))
                s.initialize(at: 1, to: Item(2, in: probe))
                unsafe s[1, below: 2].bump()
                unsafe s.swapAt(0, 1, below: 2)
                unsafe s.swapAt(1, 1, below: 2)
                let first = unsafe s[0, below: 2].id
                let value = unsafe s[0, below: 2].value
                let second = unsafe s[1, below: 2].id
                #expect(first == 2)
                #expect(value == 1)
                #expect(second == 1)
                #expect(probe.destroyed.isEmpty)
                s.deinitialize(range: 0..<2)
                #expect(probe.sorted == [1, 2])
            }

            @Test(.timeLimit(.minutes(1)))
            func `a slot at the count is not read, written or swapped, though it is within the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: 4)
                    s.fill(with: 1)
                    _ = unsafe s[2, below: 2]
                }
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: 4)
                    s.fill(with: 1)
                    unsafe s[2, below: 2] = 7
                }
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: 4)
                    s.fill(with: 1)
                    unsafe s.swapAt(0, 2, below: 2)
                }
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: 4)
                    s.fill(with: 1)
                    unsafe s.swapAt(2, 0, below: 2)
                }
            }

            @Test
            func `span projects the first count slots`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10, in: probe))
                s.initialize(at: 1, to: Item(2, value: 20, in: probe))
                s.initialize(at: 2, to: Item(3, value: 30, in: probe))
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
            func `mutable span mutates in place`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10, in: probe))
                s.initialize(at: 1, to: Item(2, value: 20, in: probe))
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
            func `edit commits the count the output ends with`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                var count: Tagged<Item, Cardinal> = .zero
                unsafe s.edit(count: &count) { output in
                    output.append(Item(1, value: 100, in: probe))
                    output.append(Item(2, value: 200, in: probe))
                }
                let v0 = s[0].value
                let v1 = s[1].value
                #expect(count == Tagged<Item, Cardinal>(2))
                #expect(v0 == 100)
                #expect(v1 == 200)
                unsafe s.edit(count: &count) { output in
                    _ = output.removeLast()
                }
                #expect(count == Tagged<Item, Cardinal>(1))
                #expect(probe.destroyed == [2])
                s.deinitialize(range: 0..<1)
            }

            @Test
            func `append adding capacity windows the tail exactly`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, value: 10, in: probe))
                var count: Tagged<Item, Cardinal> = .one
                var seenCapacity = -1
                var seenIsFull = false
                unsafe s.append(count: &count, addingCapacity: Tagged<Item, Cardinal>(2)) { span in
                    seenCapacity = span.capacity
                    span.append(Item(2, value: 20, in: probe))
                    span.append(Item(3, value: 30, in: probe))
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
                unsafe s.append(count: &count, addingCapacity: .zero) { span in
                    zeroCapacity = span.capacity
                    zeroIsFull = span.isFull
                }
                #expect(zeroCapacity == 0)
                #expect(zeroIsFull)
                #expect(count == Tagged<Item, Cardinal>(3))
                s.deinitialize(range: 0..<3)
            }

            @Test
            func `append, edit and the mutable span reach the last slot of the capacity`() throws {
                var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(3))
                var count: Tagged<Int, Cardinal> = .one
                s.initialize(at: 0, to: 1)
                unsafe s.append(count: &count, addingCapacity: 2) { output in
                    output.append(2)
                    output.append(3)
                }
                #expect(count == 3)
                unsafe s.edit(count: &count) { output in
                    _ = output.removeLast()
                    output.append(4)
                }
                var elements = s.mutableSpan(count: 3)
                elements[2] += 1
                let values = [s[0], s[1], s[2]]
                #expect(values == [1, 2, 5])
            }

            @Test
            func `an append of no elements to an empty storage keeps it empty`() throws {
                var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(1))
                var count: Tagged<Int, Cardinal> = .zero
                var room = -1
                unsafe s.append(count: &count, addingCapacity: 0) { output in room = output.freeCapacity }
                #expect(room == 0)
                #expect(count == .zero)
            }

            @Test
            func `an edit that gives its output away ends the elements and counts none`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(2))
                var count: Tagged<Item, Cardinal> = .zero
                unsafe s.edit(count: &count) { output in output.append(Item(1, in: probe)) }
                #expect(count == .one)
                unsafe s.edit(count: &count) { output in output = OutputSpan() }
                #expect(count == .zero)
                #expect(probe.destroyed == [1])
            }

            @Test
            func `an append that gives its output away leaves the count as it was`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(3))
                var count: Tagged<Item, Cardinal> = .zero
                unsafe s.append(count: &count, addingCapacity: 1) { output in output.append(Item(1, in: probe)) }
                unsafe s.append(count: &count, addingCapacity: 2) { output in
                    output.append(Item(2, in: probe))
                    output = OutputSpan()
                }
                #expect(count == .one)
                #expect(probe.destroyed == [2])
                s.deinitialize(range: 0..<1)
            }

            @Test
            func `append adding capacity commits partial appends on throw`() throws {
                let probe = Probe()
                enum Deliberate: Swift::Error { case thrown }
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                var count: Tagged<Item, Cardinal> = .zero
                var didThrow = false
                do {
                    try unsafe s.append(
                        count: &count,
                        addingCapacity: Tagged<Item, Cardinal>(3)
                    ) { span throws(Deliberate) in
                        span.append(Item(1, value: 10, in: probe))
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
            func `deinitialize range destroys each element of any range once`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(8))
                for id in 1...5 {
                    s.initialize(at: Index<Item>(_unchecked: Ordinal(UInt(id - 1))), to: Item(id, in: probe))
                }

                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(1))..<Index<Item>(_unchecked: Ordinal(3)))

                #expect(probe.sorted == [2, 3])
                let first = s[0].id
                let fourth = s[3].id
                #expect(first == 1)
                #expect(fourth == 4)

                s.deinitialize(at: 0)
                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(3))..<Index<Item>(_unchecked: Ordinal(5)))
                #expect(probe.sorted == [1, 2, 3, 4, 5])
            }

            @Test
            func `deinitialize of an empty range destroys nothing`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                s.initialize(at: 0, to: Item(1, in: probe))

                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(1))..<Index<Item>(_unchecked: Ordinal(1)))

                #expect(probe.destroyed == [])
                _ = s.move(at: 0)
            }

            @Test
            func `fill shares one element among every slot`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(3))

                s.fill(with: Item(1, in: probe))

                let sharesOneElement = s[0] === s[1] && s[1] === s[2]
                #expect(sharesOneElement)
                #expect(probe.destroyed == [])
                s.deinitialize(range: 0..<3)
                #expect(probe.destroyed == [1])
            }

            @Test
            func `fill writes the element into every slot`() throws {
                var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(5))

                s.fill(with: 7)

                let values = [s[0], s[1], s[2], s[3], s[4]]
                #expect(values == [7, 7, 7, 7, 7])
            }

            @Test
            func `copy to another storage copies the leading slots and leaves the source whole`() throws {
                let probe = Probe()
                var source = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                source.initialize(at: 0, to: Item(1, in: probe))
                source.initialize(at: 1, to: Item(2, in: probe))
                source.initialize(at: 2, to: Item(3, in: probe))
                var destination = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(8))

                unsafe source.copy(to: &destination, count: 2)

                let ids = [destination[0].id, destination[1].id]
                #expect(ids == [1, 2])
                let sharesTheElements = destination[0] === source[0] && destination[1] === source[1]
                #expect(sharesTheElements)
                destination.deinitialize(range: 0..<2)
                #expect(probe.destroyed == [])
                source.deinitialize(range: 0..<3)
                #expect(probe.sorted == [1, 2, 3])
            }

            @Test
            func `move to another storage carries the leading slots across`() throws {
                let probe = Probe()
                var destination = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(8))
                do {
                    var source = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                    source.initialize(at: 0, to: Item(1, in: probe))
                    source.initialize(at: 1, to: Item(2, in: probe))
                    source.initialize(at: 2, to: Item(3, in: probe))

                    unsafe source.move(to: &destination, count: 3)
                }
                #expect(probe.destroyed == [])
                let ids = [destination[0].id, destination[1].id, destination[2].id]
                #expect(ids == [1, 2, 3])
                destination.deinitialize(range: 0..<3)
                #expect(probe.sorted == [1, 2, 3])
            }

            @Test
            func `teardown destroys no element, as the storage keeps no ledger`() throws {
                let probe = Probe()
                let item = Item(1, in: probe)
                do {
                    var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(2))
                    s.initialize(at: 0, to: item)
                    s.initialize(at: 1, to: item)
                    s.deinitialize(at: 1)
                }
                #expect(probe.destroyed == [])
                #expect(item.id == 1)
            }

            @Test
            func `copy deep copies the ranges of the ledger it is given`() throws {
                var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(6))
                for i in (0..<6) {
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(UInt(i))), to: i)
                }
                let wrapped = Store.Initialization<Int>.two(
                    first: Index<Int>(_unchecked: Ordinal(4))..<Index<Int>(_unchecked: Ordinal(6)),
                    second: Index<Int>(_unchecked: Ordinal(0))..<Index<Int>(_unchecked: Ordinal(2))
                )
                var dup = unsafe s.copy(wrapped)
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
            func `sendable admits move-only elements (W2-F1 regression)`() throws {
                let moveOnly = try DenseStorage<MoveOnlyElement>(
                    minimumCapacity: Tagged<MoveOnlyElement, Cardinal>(1)
                )
                requireSendable(moveOnly)
                let copyable = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(1))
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
                    let s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s[Index<Int>(_unchecked: Ordinal(2))]
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `initialize traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.initialize(at: Index<Int>(_unchecked: Ordinal(2)), to: 1)
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `move traps on a slot outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s.move(at: Index<Int>(_unchecked: Ordinal(2)))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `span with a count beyond the capacity traps`() async {
                await #expect(processExitsWith: .failure) {
                    let s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s.span(count: Tagged<Int, Cardinal>(3)).count
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `mutable span with a count beyond the capacity traps`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s.mutableSpan(count: Tagged<Int, Cardinal>(3)).count
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `deinitialize range traps on a range outside the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.deinitialize(range: Index<Int>(_unchecked: Ordinal(2))..<Index<Int>(_unchecked: Ordinal(4)))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `deinitialize range traps on a range past the range of Int`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    let first = UInt(Int.max) + 1
                    s.deinitialize(range: Index<Int>(_unchecked: Ordinal(first))..<Index<Int>(_unchecked: Ordinal(first + 1)))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `move initialize traps where the run passes the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    s.moveInitialize(from: 0, to: 1, count: 2)
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `edit traps on a count beyond the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    var count: Tagged<Int, Cardinal> = 3
                    unsafe s.edit(count: &count) { _ in }
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `append traps where the budget passes the capacity`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    var count: Tagged<Int, Cardinal> = 1
                    unsafe s.append(count: &count, addingCapacity: 2) { _ in }
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `append traps on a count past the range of Int`() async {
                await #expect(processExitsWith: .failure) {
                    var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    var count = Tagged<Int, Cardinal>(UInt.max)
                    unsafe s.append(count: &count, addingCapacity: 2) { _ in }
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `copy to a storage too small for the count traps`() async {
                await #expect(processExitsWith: .failure) {
                    var source = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(4))
                    source.fill(with: 7)
                    var destination = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    unsafe source.copy(to: &destination, count: Tagged<Int, Cardinal>(3))
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `move to a storage too small for the count traps`() async {
                await #expect(processExitsWith: .failure) {
                    var source = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(4))
                    source.fill(with: 7)
                    var destination = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    unsafe source.move(to: &destination, count: Tagged<Int, Cardinal>(3))
                }
            }
        }
    }
    extension `Storage.Contiguous Tests` {
        @Suite
        struct `Storage Contiguous Slot Number Tests` {

            @Test
            func `the last slot within the capacity is reachable`() throws {
                var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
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
            func `storage without capacity holds one slot address for every instance`() throws {
                let first = try Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Int>(
                    minimumCapacity: Tagged<Int, Cardinal>(0)
                )
                let second = try Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Int>(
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
                    let s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(2))
                    _ = s[Index<Int>(_unchecked: Ordinal(UInt.max))]
                }
            }

            @Test(.timeLimit(.minutes(1)))
            func `a storage without capacity traps on its first slot`() async {
                await #expect(processExitsWith: .failure) {
                    let s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(0))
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
        @Suite
        struct `Storage Contiguous Protocol Dispatch Tests` {

            @Test
            func `generic code deinitializes a range that is not the tail`() throws {
                let probe = Probe()
                var s = try DenseStorage<Item>(minimumCapacity: Tagged<Item, Cardinal>(4))
                for id in 1...4 {
                    s.initialize(at: Index<Item>(_unchecked: Ordinal(UInt(id - 1))), to: Item(id, in: probe))
                }

                deinitializeThroughTheProtocol(
                    &s,
                    range: Index<Item>(_unchecked: Ordinal(0))..<Index<Item>(_unchecked: Ordinal(2))
                )

                #expect(probe.sorted == [1, 2])
                s.deinitialize(range: Index<Item>(_unchecked: Ordinal(2))..<Index<Item>(_unchecked: Ordinal(4)))
            }

            @Test
            func `generic code reads the span of the first count slots`() throws {
                var s = try DenseStorage<Int>(minimumCapacity: Tagged<Int, Cardinal>(4))
                s.fill(with: 1)
                #expect(spanThroughTheProtocol(s, count: Tagged<Int, Cardinal>(3)) == 3)
            }

            @Test
            func `an empty region whose address is null has an empty span`() {
                let storage = Storage<Unaddressed>.Contiguous<Int>(allocation: Unaddressed())
                let count = storage.span(count: .zero).count
                #expect(count == 0)
            }
        }
    }
#endif
