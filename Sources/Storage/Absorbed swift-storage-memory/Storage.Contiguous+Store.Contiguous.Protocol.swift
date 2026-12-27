#if Memory
    public import Cardinal
    public import Index
    public import Memory
    public import Span
    public import Store
    public import Tagged

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @inlinable
        @_lifetime(borrow self)
        public func span(count: Index<Element>.Count) -> Swift::Span<Element> {
            let span = unsafe Swift::Span(_unsafeElements: _slots(first: count))
            return unsafe _overrideLifetime(span, borrowing: self)
        }

        @_lifetime(&self)
        @inlinable
        public mutating func mutableSpan(count: Index<Element>.Count) -> Span<Element>.Mutable {
            let span = unsafe Span<Element>.Mutable(_unsafeElements: _slots(first: count))
            return unsafe _overrideLifetime(span, mutating: &self)
        }

        @unsafe
        @inlinable
        public mutating func edit<R: ~Copyable, Failure: Swift::Error>(
            count: inout Index<Element>.Count,
            _ body: (inout Span<Element>.Output) throws(Failure) -> R
        ) throws(Failure) -> R {
            precondition(count <= self.capacity)
            let buffer = unsafe _slots(first: capacity)
            var output = unsafe Span<Element>.Output(
                buffer: buffer,
                initializedCount: Int(bitPattern: count)
            )
            defer {
                let committed = unsafe output._committed(to: buffer)
                output = Span<Element>.Output()
                count = Tagged<Element, Cardinal>(UInt(bitPattern: committed))
            }
            return try body(&output)
        }

        @unsafe
        @inlinable
        public mutating func append<R: ~Copyable, Failure: Swift::Error>(
            count: inout Index<Element>.Count,
            addingCapacity budget: Index<Element>.Count,
            initializingWith body: (inout Span<Element>.Output) throws(Failure) -> R
        ) throws(Failure) -> R {
            let frontier = Self._number(count)
            let buffer = unsafe _slots(from: frontier, count: Self._number(budget))
            var output = unsafe Span<Element>.Output(buffer: buffer, initializedCount: 0)
            defer {
                let committed = unsafe output._committed(to: buffer)
                output = Span<Element>.Output()
                count = Tagged<Element, Cardinal>(UInt(bitPattern: frontier &+ committed))
            }
            return try body(&output)
        }
    }

    extension Storage.Contiguous: Store.Contiguous.`Protocol`
    where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {}
#endif
