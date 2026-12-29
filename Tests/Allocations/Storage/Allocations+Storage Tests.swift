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
        private static func dense() -> Dense {
            Dense(allocation: Memory.Allocator(Memory.Heap(byteCount: 32, alignment: .`8`)))
        }

        private static func headed() -> Headed {
            Headed(header: 1, capacity: 2) { $0.append(repeating: 0, count: 2) }!
        }

        @Test
        func `Contiguous capacity by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.capacity", expected: 0) { Benchmark.consume(dense.capacity) }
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
            var dense = Self.dense()
            Self.record("Storage.Contiguous.copy(_:)", expected: 1) {
                let made = unsafe dense.copy(.empty)
                Benchmark.consume(made.capacity)
            }
        }

        @Test
        func `Contiguous initialize by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.initialize(at:to:)", expected: 0) {
                dense.initialize(at: 0, to: 1)
                Benchmark.consume(dense.move(at: 0))
            }
        }

        @Test
        func `Contiguous move by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.move(at:)", expected: 0) {
                dense.initialize(at: 0, to: 2)
                Benchmark.consume(dense.move(at: 0))
            }
        }

        @Test
        func `Contiguous subscript by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.subscript(_:)", expected: 0) {
                dense.initialize(at: 0, to: 3)
                Benchmark.consume(dense[0])
                dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous subscript below a count by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.subscript(_:below:)", expected: 0) {
                dense.initialize(at: 0, to: 3)
                Benchmark.consume(unsafe dense[0, below: 1])
                dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous swapAt below a count by hand`() {
            var dense = Self.dense()
            dense.initialize(at: 0, to: 3)
            dense.initialize(at: 1, to: 4)
            Self.record("Storage.Contiguous.swapAt(_:_:below:)", expected: 0) {
                unsafe dense.swapAt(0, 1, below: 2)
                Benchmark.consume(dense[0])
            }
        }

        @Test
        func `Contiguous deinitialize at by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.deinitialize(at:)", expected: 0) {
                dense.initialize(at: 0, to: 4)
                dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous deinitialize range by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.deinitialize(range:)", expected: 0) {
                dense.initialize(at: 0, to: 5)
                dense.deinitialize(range: 0..<1)
            }
        }

        @Test
        func `Contiguous fill by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.fill(with:)", expected: 0) {
                dense.fill(with: 6)
                dense.deinitialize(range: 0..<4)
            }
        }

        @Test
        func `Contiguous copy to by hand`() {
            var dense = Self.dense()
            var other = Self.dense()
            Self.record("Storage.Contiguous.copy(to:count:)", expected: 0) {
                dense.initialize(at: 0, to: 7)
                unsafe dense.copy(to: &other, count: 1)
                dense.deinitialize(at: 0)
                other.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous move initialize by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.moveInitialize(from:to:count:)", expected: 0) {
                dense.initialize(at: 0, to: 8)
                dense.moveInitialize(from: 0, to: 1, count: 1)
                dense.deinitialize(at: 1)
            }
        }

        @Test
        func `Contiguous move to by hand`() {
            var dense = Self.dense()
            var other = Self.dense()
            Self.record("Storage.Contiguous.move(to:count:)", expected: 0) {
                dense.initialize(at: 0, to: 8)
                unsafe dense.move(to: &other, count: 1)
                other.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous append adding capacity by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.append(count:addingCapacity:initializingWith:)", expected: 0) {
                var count: Tagged<Int, Cardinal> = .zero
                unsafe dense.append(count: &count, addingCapacity: 1) { output in output.append(9) }
                dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Contiguous span by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.span(count:)", expected: 0) {
                Benchmark.consume(dense.span(count: 0).count)
            }
        }

        @Test
        func `Contiguous mutable span count by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.mutableSpan(count:)", expected: 0) {
                Benchmark.consume(dense.mutableSpan(count: 0).count)
            }
        }

        @Test
        func `Contiguous edit by hand`() {
            var dense = Self.dense()
            Self.record("Storage.Contiguous.edit(count:_:)", expected: 0) {
                var count: Tagged<Int, Cardinal> = .zero
                unsafe dense.edit(count: &count) { output in output.append(10) }
                dense.deinitialize(at: 0)
            }
        }

        @Test
        func `Headed init by hand`() {
            Self.record("Storage.Headed.init(header:capacity:initializingWith:)", expected: 1) {
                let made = Headed(header: 1, capacity: 2) { $0.append(repeating: 0, count: 2) }!
                Benchmark.consume(made.count)
            }
        }

        @Test
        func `Headed init adopting by hand`() {
            Self.record("Storage.Headed.init(adopting:count:)", expected: 1) {
                let made = Headed(header: 1, capacity: 2) { $0.append(repeating: 0, count: 2) }!
                let again = unsafe Headed(adopting: made.take(), count: 2)
                Benchmark.consume(again.count)
            }
        }

        @Test
        func `Headed take by hand`() {
            Self.record("Storage.Headed.take()", expected: 1) {
                let made = Headed(header: 1, capacity: 2) { $0.append(repeating: 0, count: 2) }!
                Benchmark.consume(unsafe made.take().capacity)
            }
        }

        @Test
        func `Headed count by hand`() {
            var headed = Self.headed()
            Self.record("Storage.Headed.count", expected: 0) { Benchmark.consume(headed.count) }
        }

        @Test
        func `Headed header by hand`() {
            var headed = Self.headed()
            Self.record("Storage.Headed.header", expected: 0) {
                headed.header &+= 1
                Benchmark.consume(headed.header)
            }
        }

        @Test
        func `Headed span by hand`() {
            var headed = Self.headed()
            Self.record("Storage.Headed.span", expected: 0) { Benchmark.consume(headed.span.count) }
        }

        @Test
        func `Headed mutable span by hand`() {
            var headed = Self.headed()
            Self.record("Storage.Headed.mutableSpan", expected: 0) { Benchmark.consume(headed.mutableSpan.count) }
        }

        @Test
        func `Headed init adopting at offset by hand`() {
            Self.record("Storage.Headed.init(adopting:count:offset:)", expected: 1) {
                let made = Headed(header: 1, capacity: 2) { $0.append(repeating: 0, count: 2) }!
                let offset = made.offset
                let again = unsafe Headed(adopting: made.take(), count: 2, offset: offset)
                Benchmark.consume(again.count)
            }
        }

        @Test
        func `Headed base by hand`() {
            var headed = Self.headed()
            Self.record("Storage.Headed.base", expected: 0) { Benchmark.consume(headed.base) }
        }

        @Test
        func `Headed restate by hand`() {
            var headed = Self.headed()
            Self.record("Storage.Headed.restate(count:)", expected: 0) {
                unsafe headed.restate(count: 2)
                Benchmark.consume(headed.count)
            }
        }

        @Test
        func `Generational capacity by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.capacity", expected: 0) { Benchmark.consume(slots.capacity) }
        }

        @Test
        func `Generational count by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.count", expected: 0) { Benchmark.consume(slots.count) }
        }

        @Test
        func `Generational isEmpty by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.isEmpty", expected: 0) { Benchmark.consume(slots.isEmpty) }
        }

        @Test
        func `Generational init slot capacity by hand`() {
            Self.record("Storage.Generational.init(slotCapacity:)", expected: 3) {
                do throws(Memory.Pool.Error) {
                    let made = try Slots(slotCapacity: 4)
                    Benchmark.consume(made.capacity)
                } catch {
                    Benchmark.consume(0)
                }
            }
        }

        @Test
        func `Generational clone by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.clone()", expected: 3) {
                let made = slots.clone()
                Benchmark.consume(made.count)
            }
        }

        @Test
        func `Generational reserve by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.reserve(minimum:)", expected: 0) {
                do throws(Memory.Pool.Error) { try slots.reserve(minimum: 2) } catch { Benchmark.consume(1) }
                Benchmark.consume(slots.capacity)
            }
        }

        @Test
        func `Generational insert by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.insert(_:)", expected: 0) {
                let handle = slots.insert(11)
                Benchmark.consume(slots.remove(handle))
            }
        }

        @Test
        func `Generational remove by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.remove(_:)", expected: 0) {
                let handle = slots.insert(12)
                Benchmark.consume(slots.remove(handle))
            }
        }

        @Test
        func `Generational contains by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            let held = slots.insert(7)
            Self.record("Storage.Generational.contains(_:)", expected: 0) {
                Benchmark.consume(slots.contains(held))
            }
        }

        @Test
        func `Generational handle at by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.handle(at:)", expected: 0) {
                Benchmark.consume(slots.handle(at: 0))
            }
        }

        @Test
        func `Generational subscript handle by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            let held = slots.insert(7)
            Self.record("Storage.Generational.subscript(_: Store.Generational.Handle)", expected: 0) {
                Benchmark.consume(slots[held])
            }
        }

        @Test
        func `Generational subscript slot by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.subscript(_: Index<Element>)", expected: 0) {
                Benchmark.consume(slots[0 as Index<Int>])
            }
        }

        @Test
        func `Generational initialize by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.initialize(at:to:)", expected: 0) {
                let next = slots.insert(0)
                _ = slots.remove(next)
                let slot = Index<Int>(Ordinal(UInt(next.index)))
                slots.initialize(at: slot, to: 13)
                Benchmark.consume(slots.move(at: slot))
            }
        }

        @Test
        func `Generational move by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.move(at:)", expected: 0) {
                let next = slots.insert(0)
                _ = slots.remove(next)
                let slot = Index<Int>(Ordinal(UInt(next.index)))
                slots.initialize(at: slot, to: 14)
                Benchmark.consume(slots.move(at: slot))
            }
        }

        @Test
        func `Generational forEach by hand`() throws {
            var slots = try Slots(slotCapacity: 4)
            _ = slots.insert(7)
            Self.record("Storage.Generational.forEach(_:)", expected: 0) {
                slots.forEach { Benchmark.consume($0) }
            }
        }

        @Test
        func `Generational removeAll by hand`() {
            Self.record("Storage.Generational.removeAll()", expected: 3) {
                do throws(Memory.Pool.Error) {
                    var made = try Slots(slotCapacity: 2)
                    _ = made.insert(15)
                    made.removeAll()
                    Benchmark.consume(made.count)
                } catch {
                    Benchmark.consume(0)
                }
            }
        }
    }
#endif
