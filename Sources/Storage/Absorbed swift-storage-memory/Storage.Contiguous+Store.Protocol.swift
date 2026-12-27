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
        public mutating func deinitialize(at slot: Index<Element>) {
            unsafe _ptr(at: slot).deinitialize(count: 1)
        }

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
            _ = unsafe _slots(destination..<destination.advance.saturating(by: count))
                .moveInitialize(fromContentsOf: _slots(source..<source.advance.saturating(by: count)))
        }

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

        @inlinable
        public func copy(to destination: inout Self, count: Index<Element>.Count) {
            _ = unsafe destination._slots(first: count).initialize(fromContentsOf: _slots(first: count))
        }
    }

    extension Storage.Contiguous: Store.`Protocol`
    where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {}
#endif
