#if Memory
    public import Index
    public import Memory
    public import Store
    public import Tagged

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @inlinable
        public subscript(slot: Index<Element>) -> Element {
            _read {
                let pointer = unsafe _ptr(at: slot)
                yield unsafe pointer.pointee
            }
            _modify {
                let pointer = unsafe _ptr(at: slot)
                yield &(unsafe pointer.pointee)
            }
        }

        @unsafe
        @inlinable
        public subscript(slot: Index<Element>, below count: Index<Element>.Count) -> Element {
            _read {
                let pointer = unsafe _ptr(at: slot, below: count)
                yield unsafe pointer.pointee
            }
            _modify {
                let pointer = unsafe _ptr(at: slot, below: count)
                yield &(unsafe pointer.pointee)
            }
        }

        @unsafe
        @inlinable
        public mutating func swapAt(
            _ i: Index<Element>,
            _ j: Index<Element>,
            below count: Index<Element>.Count
        ) {
            let first = unsafe _ptr(at: i, below: count)
            let second = unsafe _ptr(at: j, below: count)
            guard i != j else { return }
            let element = unsafe first.move()
            unsafe first.moveInitialize(from: second, count: 1)
            unsafe second.initialize(to: element)
        }

        @inlinable
        public mutating func initialize(at slot: Index<Element>, to element: consuming Element) {
            unsafe _ptr(at: slot).initialize(to: element)
        }

        @inlinable
        public mutating func move(at slot: Index<Element>) -> Element {
            unsafe _ptr(at: slot).move()
        }
    }

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @inlinable
        public mutating func deinitialize(range: Swift::Range<Index<Element>>) {
            unsafe _slots(range).deinitialize()
        }

        @inlinable
        public mutating func moveInitialize(
            from source: Index<Element>,
            to destination: Index<Element>,
            count: Index<Element>.Count
        ) {
            guard count > .zero, source != destination else { return }
            let length = Self._number(count)
            _ = unsafe _slots(from: Self._number(destination), count: length)
                .moveInitialize(fromContentsOf: _slots(from: Self._number(source), count: length))
        }

        @unsafe
        @inlinable
        public mutating func move(to destination: inout Self, count: Index<Element>.Count) {
            _ = unsafe destination._slots(first: count).moveInitialize(fromContentsOf: _slots(first: count))
        }
    }

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: Copyable {

        @inlinable
        public mutating func fill(with element: borrowing Element) {
            unsafe _slots(first: capacity).initialize(repeating: copy element)
        }

        @unsafe
        @inlinable
        public func copy(to destination: inout Self, count: Index<Element>.Count) {
            _ = unsafe destination._slots(first: count).initialize(fromContentsOf: _slots(first: count))
        }
    }

    extension Storage.Contiguous: Store.`Protocol`
    where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {}
#endif
