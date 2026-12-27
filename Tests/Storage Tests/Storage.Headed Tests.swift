#if Memory
    import Index
    import Memory
    import Memory_Small
    import Storage
    import Storage_Test_Shims
    import Testing

    @Suite struct `Storage.Headed Tests` {

        private typealias Headed<Header: ~Copyable, Element: ~Copyable> =
            Storage<Memory.Heap>.Headed<Header, Element>

        private final class Tally {
            var destroyed: [Int] = []
        }

        private struct Token: ~Copyable {
            let number: Int
            let tally: Tally
            deinit { tally.destroyed.append(number) }
        }

        private enum Refusal: Swift.Error {
            case third
        }

        @Test func `a header narrower than its elements leaves both readable and aligned`() {
            var storage = Headed<UInt8, UInt64>(header: 7, capacity: 3) { output in
                for value in 1...3 as ClosedRange<UInt64> { output.append(value) }
            }!
            storage.header += 1
            var elements = storage.mutableSpan
            elements[2] = UInt64.max
            #expect(storage.header == 8)
            #expect(storage.count == 3)
            #expect(storage.span[0] == 1)
            #expect(storage.span[1] == 2)
            #expect(storage.span[2] == UInt64.max)
        }

        @Test func `a header wider than its elements is not touched by a write to them`() {
            var storage = Headed<UInt64, UInt8>(header: UInt64.max, capacity: 5) { output in
                output.append(repeating: 0, count: 5)
            }!
            var elements = storage.mutableSpan
            for index in elements.indices { elements[index] = UInt8(index) }
            #expect(storage.header == UInt64.max)
            storage.header = 0
            #expect(storage.span[0] == 0)
            #expect(storage.span[4] == 4)
        }

        @Test func `zero elements hold only the header`() {
            let tally = Tally()
            do {
                let storage = Headed<Token, UInt64>(header: Token(number: 0, tally: tally), capacity: 0) { _ in }!
                let length = storage.span.count
                #expect(length == 0)
                #expect(storage.header.number == 0)
                #expect(tally.destroyed.isEmpty)
            }
            #expect(tally.destroyed == [0])
        }

        @Test func `the header and every element are destroyed exactly once`() {
            let tally = Tally()
            do {
                let storage = Headed<Token, Token>(header: Token(number: 0, tally: tally), capacity: 3) { output in
                    for number in 1...3 { output.append(Token(number: number, tally: tally)) }
                }!
                #expect(storage.span[2].number == 3)
                #expect(tally.destroyed.isEmpty)
            }
            #expect(tally.destroyed.sorted() == [0, 1, 2, 3])
        }

        @Test func `an initialization that throws destroys what it made exactly once`() {
            let tally = Tally()
            #expect(throws: Refusal.third) {
                _ = try Headed<Token, Token>(header: Token(number: 0, tally: tally), capacity: 3) { output throws(Refusal) in
                    output.append(Token(number: 1, tally: tally))
                    output.append(Token(number: 2, tally: tally))
                    throw .third
                }
            }
            #expect(tally.destroyed.sorted() == [0, 1, 2])
        }

        @Test func `an allocation given up and taken over again keeps its contents`() {
            let tally = Tally()
            do {
                let storage = Headed<Token, Token>(header: Token(number: 0, tally: tally), capacity: 2) { output in
                    for number in 1...2 { output.append(Token(number: number, tally: tally)) }
                }!
                let raw = unsafe storage.take().take()
                #expect(tally.destroyed.isEmpty)
                let again = unsafe Headed<Token, Token>(
                    adopting: Memory.Heap(adopting: UnsafeMutableRawBufferPointer(start: raw.base, count: Int(bitPattern: raw.capacity))),
                    count: 2
                )
                #expect(again.header.number == 0)
                #expect(again.span[1].number == 2)
            }
            #expect(tally.destroyed.sorted() == [0, 1, 2])
        }

        @Test func `an inline allocation carries the header and the elements with it`() {
            let tally = Tally()
            do {
                let storage = Storage<Memory.Small<128>>.Headed<Token, Token>(
                    header: Token(number: 0, tally: tally),
                    capacity: 2
                ) { output in
                    for number in 1...2 { output.append(Token(number: number, tally: tally)) }
                }!
                let moved = storage
                #expect(moved.header.number == 0)
                #expect(moved.span[0].number == 1)
                #expect(moved.span[1].number == 2)
            }
            #expect(tally.destroyed.sorted() == [0, 1, 2])
        }

        @Test func `a C structure with a flexible array member goes from C to Swift and back`() throws {
            let layout = try Memory.Layout(header: storage_samples.self, element: UInt16.self, count: 4)
            #expect(layout.offset == Memory.Address.Count(UInt(storage_samples_offset())))
            let memory = unsafe Memory.Heap(byteCount: layout.size, alignment: layout.alignment).take()
            unsafe storage_samples_set_head(memory.base, 4, 1)
            for index in 0..<4 as Range<UInt32> {
                unsafe storage_samples_set_value(memory.base, index, UInt16(index) + 1)
            }

            var storage = unsafe Headed<storage_samples, UInt16>(
                adopting: Memory.Heap(adopting: UnsafeMutableRawBufferPointer(start: memory.base, count: Int(bitPattern: memory.capacity))),
                count: 4
            )
            #expect(storage.header.count == 4)
            #expect(storage.span[3] == 4)
            storage.header.scale = 10
            var elements = storage.mutableSpan
            elements[3] = 100

            let heap = unsafe storage.take()
            let base = unsafe UnsafeRawPointer(UnsafeMutableRawPointer(unchecked: heap.base))
            #expect(unsafe storage_samples_scale(base) == 10)
            #expect(unsafe storage_samples_value(base, 0) == 1)
            #expect(unsafe storage_samples_value(base, 3) == 100)
        }

        @Test func `a C member that starts in the tail padding of its structure has another offset than the layout`() throws {
            let layout = try Memory.Layout(header: storage_padded.self, element: UInt8.self, count: 1)
            #expect(layout.offset == 16)
            #expect(storage_padded_offset() == 9)
        }

        @Test func `a stated offset puts the elements where it says`() {
            let heap = Memory.Heap(byteCount: 40, alignment: .`8`)
            let base = heap.base
            let raw = unsafe UnsafeMutableRawPointer(unchecked: base)
            unsafe raw.storeBytes(of: 7, as: UInt64.self)
            unsafe (raw + 24).storeBytes(of: 11, as: UInt64.self)
            unsafe (raw + 32).storeBytes(of: 13, as: UInt64.self)
            let storage = unsafe Headed<UInt64, UInt64>(adopting: heap, count: 2, offset: 24)
            #expect(storage.offset == 24)
            #expect(storage.base == base)
            #expect(storage.header == 7)
            #expect(storage.span[0] == 11)
            #expect(storage.span[1] == 13)
        }

        @Test func `a restated count is the number of elements given and destroyed`() {
            let tally = Tally()
            do {
                var storage = Headed<Token, Token>(header: Token(number: 0, tally: tally), capacity: 3) { output in
                    for number in 1...3 { output.append(Token(number: number, tally: tally)) }
                }!
                unsafe storage.restate(count: 2)
                let length = storage.span.count
                #expect(length == 2)
                #expect(tally.destroyed.isEmpty)
            }
            #expect(tally.destroyed.sorted() == [0, 1, 2])
        }

        @Test func `an offset inside the header is refused`() async {
            await #expect(processExitsWith: .failure) {
                let heap = Memory.Heap(byteCount: 32, alignment: .`8`)
                _ = unsafe Storage<Memory.Heap>.Headed<UInt64, UInt8>(adopting: heap, count: 1, offset: 4)
            }
        }

        @Test func `an offset that misaligns the elements is refused`() async {
            await #expect(processExitsWith: .failure) {
                let heap = Memory.Heap(byteCount: 32, alignment: .`8`)
                _ = unsafe Storage<Memory.Heap>.Headed<UInt8, UInt64>(adopting: heap, count: 1, offset: 4)
            }
        }

        @Test func `a restated count past the capacity is refused`() async {
            await #expect(processExitsWith: .failure) {
                var storage = Storage<Memory.Heap>.Headed<UInt64, UInt8>(header: 1, capacity: 1) { $0.append(1) }!
                unsafe storage.restate(count: 2)
            }
        }

        @Test func `an allocation less aligned than its layout is refused`() async {
            await #expect(processExitsWith: .failure) {
                let heap = Memory.Heap(byteCount: 32, alignment: .`16`)
                let inner = unsafe Memory.Heap(adopting: UnsafeMutableRawBufferPointer(start: UnsafeMutableRawPointer(unchecked: heap.base) + 1, count: 31))
                _ = unsafe Storage<Memory.Heap>.Headed<UInt64, UInt8>(adopting: inner, count: 1).take().take()
            }
        }

        @Test func `a stated offset over an allocation that misaligns the header is refused`() async {
            await #expect(processExitsWith: .failure) {
                let heap = Memory.Heap(byteCount: 32, alignment: .`16`)
                let inner = unsafe Memory.Heap(adopting: UnsafeMutableRawBufferPointer(start: UnsafeMutableRawPointer(unchecked: heap.base) + 1, count: 31))
                _ = unsafe Storage<Memory.Heap>.Headed<UInt64, UInt8>(adopting: inner, count: 1, offset: 8).take().take()
            }
        }

        @Test func `an allocation smaller than its layout is refused`() async {
            await #expect(processExitsWith: .failure) {
                let heap = Memory.Heap(byteCount: 8, alignment: .`8`)
                _ = unsafe Storage<Memory.Heap>.Headed<UInt64, UInt8>(adopting: heap, count: 1)
            }
        }

        @Test func `an initialization that leaves an element out holds the elements it made`() {
            let tally = Tally()
            do {
                let storage = Headed<Token, Token>(header: Token(number: 0, tally: tally), capacity: 3) { output in
                    output.append(Token(number: 1, tally: tally))
                }!
                #expect(storage.count == 1)
                #expect(storage.span[0].number == 1)
                #expect(tally.destroyed.isEmpty)
            }
            #expect(tally.destroyed.sorted() == [0, 1])
        }

        @Test func `an initialization that gives its output away holds no element`() {
            let tally = Tally()
            do {
                let storage = Headed<Token, Token>(header: Token(number: 0, tally: tally), capacity: 2) { output in
                    output.append(Token(number: 1, tally: tally))
                    output = OutputSpan()
                }!
                #expect(storage.count == 0)
                #expect(tally.destroyed == [1])
            }
            #expect(tally.destroyed == [1, 0])
        }

        @Test func `a capacity whose bytes pass the range of Int gives no storage`() {
            let storage = Headed<UInt64, UInt64>(header: 1, capacity: Index<UInt64>.Count(UInt(Int.max))) { _ in }
            let isMissing = storage == nil
            #expect(isMissing)
        }

        @Test func `an adopted count past the range of Int is refused`() async {
            await #expect(processExitsWith: .failure) {
                let heap = Memory.Heap(byteCount: 40, alignment: .`8`)
                _ = unsafe Storage<Memory.Heap>.Headed<UInt64, UInt64>(
                    adopting: heap,
                    count: Index<UInt64>.Count(UInt.max),
                    offset: 24
                ).count
            }
        }

        @Test func `a stated offset with exactly the bytes of its elements is taken, and one element more is refused`() async {
            let heap = Memory.Heap(byteCount: 16, alignment: .`8`)
            unsafe UnsafeMutableRawPointer(unchecked: heap.base).initializeMemory(as: UInt64.self, repeating: 3, count: 2)
            let storage = unsafe Headed<UInt64, UInt64>(adopting: heap, count: 1, offset: 8)
            #expect(storage.span[0] == 3)
            await #expect(processExitsWith: .failure) {
                let heap = Memory.Heap(byteCount: 16, alignment: .`8`)
                _ = unsafe Storage<Memory.Heap>.Headed<UInt64, UInt64>(adopting: heap, count: 2, offset: 8).count
            }
        }

        @Test func `a restated count past the range of Int is refused`() async {
            await #expect(processExitsWith: .failure) {
                var storage = Storage<Memory.Heap>.Headed<UInt64, UInt64>(header: 1, capacity: 1) { $0.append(1) }!
                unsafe storage.restate(count: Index<UInt64>.Count(UInt.max))
            }
        }
    }
#endif
