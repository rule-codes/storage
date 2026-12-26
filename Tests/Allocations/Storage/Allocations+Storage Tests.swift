#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Cardinal
    import Index
    import Memory
    import Ordinal
    import Storage
    import Store
    import Tagged
    import Testing

    private typealias Dense = Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Int>
    private typealias Headed = Storage<Memory.Heap>.Headed<Int, Int>
    private typealias Slots = Storage<Memory.Allocator<Memory.Heap>.Pool>.Generational<Int>

    extension Allocations {
        // SAFETY: the counted suite is serialized; each test body leaves this fixture as it found it.
        nonisolated(unsafe) private static var dense = Dense.create(minimumCapacity: 4)
        // SAFETY: the counted suite is serialized; each test body leaves this fixture as it found it.
        nonisolated(unsafe) private static var other = Dense.create(minimumCapacity: 4)
        // SAFETY: the counted suite is serialized; each test body leaves this fixture as it found it.
        nonisolated(unsafe) private static var headed = Headed(header: 1, count: 2) { $0.append(repeating: 0, count: 2) }
        // SAFETY: the counted suite is serialized; each test body leaves this fixture as it found it.
        nonisolated(unsafe) private static var slots = Slots.create(slotCapacity: 4)
        // SAFETY: the counted suite is serialized; each test body leaves this fixture as it found it.
        nonisolated(unsafe) private static let held = Self.slots.insert(7)

        @Test
        func `Contiguous capacity by hand`() {
            Self.record("Storage.Contiguous.capacity", expected: 0) { Benchmark.consume(Self.dense.capacity) }
        }

        @Test
        func `Contiguous create by hand`() {
            Self.record("Storage.Contiguous.create(minimumCapacity:)", expected: 1) {
                let made = Dense.create(minimumCapacity: 4)
                Benchmark.consume(made.capacity)
            }
        }

        @Test
        func `Contiguous init minimum capacity by hand`() {
            Self.record("Storage.Contiguous.init(minimumCapacity:)", expected: 1) {
                do throws(Dense.Error) {
                    let made = try Dense(minimumCapacity: 4)
                    Benchmark.consume(made.capacity)
                } catch {
                    Benchmark.consume(0)
                }
            }
        }

        @Test
        func `Contiguous init allocation by hand`() {
            Self.record("Storage.Contiguous.init(allocation:)", expected: 1) {
                let heap = Memory.Heap(byteCount: 32, alignment: .`8`)
                let made = Dense(allocation: Memory.Allocator(heap))
                Benchmark.consume(made.capacity)
            }
        }

        @Test
        func `Contiguous copy by hand`() {
            Self.record("Storage.Contiguous.copy(_:)", expected: 1) {
                let made = Self.dense.copy(.empty)
                Benchmark.consume(made.capacity)
            }
        }

        @Test
        func `Contiguous initialize by hand`() {
            Self.record("Storage.Contiguous.initialize(at:to:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 1)
                Benchmark.consume(Self.dense.move(at: 0))
            }
        }

        @Test
        func `Contiguous move by hand`() {
            Self.record("Storage.Contiguous.move(at:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 2)
                Benchmark.consume(Self.dense.move(at: 0))
            }
        }

        @Test
        func `Contiguous subscript by hand`() {
            Self.record("Storage.Contiguous.subscript(_:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 3)
                Benchmark.consume(Self.dense[0])
                Self.dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous deinitialize at by hand`() {
            Self.record("Storage.Contiguous.deinitialize(at:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 4)
                Self.dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous deinitialize range by hand`() {
            Self.record("Storage.Contiguous.deinitialize(range:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 5)
                Self.dense.deinitialize(range: 0..<1)
            }
        }

        @Test
        func `Contiguous fill by hand`() {
            Self.record("Storage.Contiguous.fill(with:)", expected: 0) {
                Self.dense.fill(with: 6)
                Self.dense.deinitialize(range: 0..<4)
            }
        }

        @Test
        func `Contiguous copy to by hand`() {
            Self.record("Storage.Contiguous.copy(to:count:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 7)
                Self.dense.copy(to: &Self.other, count: 1)
                Self.dense.deinitialize(at: 0)
                Self.other.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous move initialize by hand`() {
            Self.record("Storage.Contiguous.moveInitialize(from:to:count:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 8)
                Self.dense.moveInitialize(from: 0, to: 1, count: 1)
                Self.dense.deinitialize(at: 1)
            }
        }

        @Test
        func `Contiguous move to by hand`() {
            Self.record("Storage.Contiguous.move(to:count:)", expected: 0) {
                Self.dense.initialize(at: 0, to: 8)
                Self.dense.move(to: &Self.other, count: 1)
                Self.other.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous append adding capacity by hand`() {
            Self.record("Storage.Contiguous.append(count:addingCapacity:initializingWith:)", expected: 0) {
                var count: Tagged<Int, Cardinal> = .zero
                Self.dense.append(count: &count, addingCapacity: 1) { output in output.append(9) }
                Self.dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous span by hand`() {
            Self.record("Storage.Contiguous.span(count:)", expected: 0) {
                Benchmark.consume(Self.dense.span(count: 0).count)
            }
        }

        @Test
        func `Contiguous mutable span count by hand`() {
            Self.record("Storage.Contiguous.mutableSpan(count:)", expected: 0) {
                Benchmark.consume(Self.dense.mutableSpan(count: 0).count)
            }
        }

        @Test
        func `Contiguous edit by hand`() {
            Self.record("Storage.Contiguous.edit(count:_:)", expected: 0) {
                var count: Tagged<Int, Cardinal> = .zero
                Self.dense.edit(count: &count) { output in output.append(10) }
                Self.dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Headed init by hand`() {
            Self.record("Storage.Headed.init(header:count:initializingWith:)", expected: 1) {
                let made = Headed(header: 1, count: 2) { $0.append(repeating: 0, count: 2) }
                Benchmark.consume(made.count)
            }
        }

        @Test
        func `Headed init adopting by hand`() {
            Self.record("Storage.Headed.init(adopting:count:)", expected: 1) {
                let made = Headed(header: 1, count: 2) { $0.append(repeating: 0, count: 2) }
                let again = unsafe Headed(adopting: made.take(), count: 2)
                Benchmark.consume(again.count)
            }
        }

        @Test
        func `Headed take by hand`() {
            Self.record("Storage.Headed.take()", expected: 1) {
                let made = Headed(header: 1, count: 2) { $0.append(repeating: 0, count: 2) }
                Benchmark.consume(unsafe made.take().capacity)
            }
        }

        @Test
        func `Headed count by hand`() {
            Self.record("Storage.Headed.count", expected: 0) { Benchmark.consume(Self.headed.count) }
        }

        @Test
        func `Headed header by hand`() {
            Self.record("Storage.Headed.header", expected: 0) {
                Self.headed.header &+= 1
                Benchmark.consume(Self.headed.header)
            }
        }

        @Test
        func `Headed span by hand`() {
            Self.record("Storage.Headed.span", expected: 0) { Benchmark.consume(Self.headed.span.count) }
        }

        @Test
        func `Headed mutable span by hand`() {
            Self.record("Storage.Headed.mutableSpan", expected: 0) { Benchmark.consume(Self.headed.mutableSpan.count) }
        }

        @Test
        func `Headed init adopting at offset by hand`() {
            Self.record("Storage.Headed.init(adopting:count:offset:)", expected: 1) {
                let made = Headed(header: 1, count: 2) { $0.append(repeating: 0, count: 2) }
                let offset = made.offset
                let again = unsafe Headed(adopting: made.take(), count: 2, offset: offset)
                Benchmark.consume(again.count)
            }
        }

        @Test
        func `Headed base by hand`() {
            Self.record("Storage.Headed.base", expected: 0) { Benchmark.consume(Self.headed.base) }
        }

        @Test
        func `Headed restate by hand`() {
            Self.record("Storage.Headed.restate(count:)", expected: 0) {
                unsafe Self.headed.restate(count: 2)
                Benchmark.consume(Self.headed.count)
            }
        }

        @Test
        func `Generational capacity by hand`() {
            Self.record("Storage.Generational.capacity", expected: 0) { Benchmark.consume(Self.slots.capacity) }
        }

        @Test
        func `Generational count by hand`() {
            Self.record("Storage.Generational.count", expected: 0) { Benchmark.consume(Self.slots.count) }
        }

        @Test
        func `Generational isEmpty by hand`() {
            Self.record("Storage.Generational.isEmpty", expected: 0) { Benchmark.consume(Self.slots.isEmpty) }
        }

        @Test
        func `Generational create by hand`() {
            Self.record("Storage.Generational.create(slotCapacity:)", expected: 3) {
                let made = Slots.create(slotCapacity: 4)
                Benchmark.consume(made.capacity)
            }
        }

        @Test
        func `Generational clone by hand`() {
            Self.record("Storage.Generational.clone()", expected: 3) {
                let made = Self.slots.clone()
                Benchmark.consume(made.count)
            }
        }

        @Test
        func `Generational reserve by hand`() {
            Self.record("Storage.Generational.reserve(minimum:)", expected: 0) {
                Self.slots.reserve(minimum: 2)
                Benchmark.consume(Self.slots.capacity)
            }
        }

        @Test
        func `Generational insert by hand`() {
            Self.record("Storage.Generational.insert(_:)", expected: 0) {
                let handle = Self.slots.insert(11)
                Benchmark.consume(Self.slots.remove(handle))
            }
        }

        @Test
        func `Generational remove by hand`() {
            Self.record("Storage.Generational.remove(_:)", expected: 0) {
                let handle = Self.slots.insert(12)
                Benchmark.consume(Self.slots.remove(handle))
            }
        }

        @Test
        func `Generational contains by hand`() {
            Self.record("Storage.Generational.contains(_:)", expected: 0) {
                Benchmark.consume(Self.slots.contains(Self.held))
            }
        }

        @Test
        func `Generational handle at by hand`() {
            Self.record("Storage.Generational.handle(at:)", expected: 0) {
                Benchmark.consume(Self.slots.handle(at: 0))
            }
        }

        @Test
        func `Generational subscript handle by hand`() {
            Self.record("Storage.Generational.subscript(_: Store.Generational.Handle)", expected: 0) {
                Benchmark.consume(Self.slots[Self.held])
            }
        }

        @Test
        func `Generational subscript slot by hand`() {
            Self.record("Storage.Generational.subscript(_: Index<Element>)", expected: 0) {
                Benchmark.consume(Self.slots[0 as Index<Int>])
            }
        }

        @Test
        func `Generational initialize by hand`() {
            Self.record("Storage.Generational.initialize(at:to:)", expected: 0) {
                let next = Self.slots.insert(0)
                _ = Self.slots.remove(next)
                let slot = Index<Int>(Ordinal(UInt(next.index)))
                Self.slots.initialize(at: slot, to: 13)
                Benchmark.consume(Self.slots.move(at: slot))
            }
        }

        @Test
        func `Generational move by hand`() {
            Self.record("Storage.Generational.move(at:)", expected: 0) {
                let next = Self.slots.insert(0)
                _ = Self.slots.remove(next)
                let slot = Index<Int>(Ordinal(UInt(next.index)))
                Self.slots.initialize(at: slot, to: 14)
                Benchmark.consume(Self.slots.move(at: slot))
            }
        }

        @Test
        func `Generational forEach by hand`() {
            Self.record("Storage.Generational.forEach(_:)", expected: 0) {
                Self.slots.forEach { Benchmark.consume($0) }
            }
        }

        @Test
        func `Generational removeAll by hand`() {
            Self.record("Storage.Generational.removeAll()", expected: 3) {
                var made = Slots.create(slotCapacity: 2)
                _ = made.insert(15)
                made.removeAll()
                Benchmark.consume(made.count)
            }
        }
    }
#endif
