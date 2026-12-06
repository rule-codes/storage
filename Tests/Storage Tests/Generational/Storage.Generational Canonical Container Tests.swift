#if Generational
    import Storage
    import Memory
    import Testing

    extension `Storage.Generational Tests` {
        @Suite
        struct `Canonical Container` {
            @Test
            func `Generational spells the sparse pool column`() {
                var g = Storage<Memory.Allocator<Memory.Heap>.Pool>.Generational<Int>.create(slotCapacity: 2)
                let h = g.insert(9)
                let live = g.contains(h)
                #expect(live)
                let removed = g.remove(h)
                #expect(removed == 9)
            }
        }
    }
#endif
