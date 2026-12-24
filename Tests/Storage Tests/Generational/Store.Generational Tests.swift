#if Generational
    import Cardinal
    import Ordinal
    import Storage
    import Store
    import Testing

    enum `Store.Generational Tests` {}

    extension `Store.Generational Tests` {
        @Suite
        struct `A handle names a slot and the generation that filled it` {
            @Test
            func `Handles to one slot differ by generation`() {
                let handle = Store::Store.Generational.Handle(index: 3, generation: 2)
                #expect(handle.index == 3)
                #expect(handle.generation == 2)
                #expect(handle != Store::Store.Generational.Handle(index: 3, generation: 3))
            }
        }
    }
#endif
