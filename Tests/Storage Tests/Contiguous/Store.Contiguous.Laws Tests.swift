#if Memory
    import Index
    import Memory
    import Storage
    import Storage_Test_Support
    import Store
    import Testing

    @Suite struct `Store.Contiguous.Laws Tests` {
        @Test(arguments: [0, 1, 5])
        func `both spans view the same elements`(count: Int) throws {
            var store = try Storage<Memory.Allocator<Memory.Heap>>.Contiguous<Int>(minimumCapacity: 8)
            for place in 0..<count {
                store.initialize(at: Index<Int>(_unchecked: .init(UInt(place))), to: place)
            }
            let initialized = Index<Int>.Count(UInt(count))
            #expect(Store.Contiguous.Laws.views(&store, count: initialized))
            for place in 0..<count {
                _ = store.move(at: Index<Int>(_unchecked: .init(UInt(place))))
            }
        }
    }
#endif
