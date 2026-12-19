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
            precondition(
                count <= _capacity,
                "Storage.Contiguous.span(count:): count exceeds capacity"
            )
            let span = unsafe Swift::Span(
                _unsafeStart: _base,
                count: Int(bitPattern: count)
            )
            return unsafe _overrideLifetime(span, borrowing: self)
        }

        @_lifetime(&self)
        @inlinable
        public mutating func mutableSpan(count: Index<Element>.Count) -> Span<Element>.Mutable {
            precondition(
                count <= _capacity,
                "Storage.Contiguous.mutableSpan(count:): count exceeds capacity"
            )
            let span = unsafe Span<Element>.Mutable(
                _unsafeStart: _base,
                count: Int(bitPattern: count)
            )
            return unsafe _overrideLifetime(span, mutating: &self)
        }

        @inlinable
        public mutating func edit<R: ~Copyable, Failure: Swift::Error>(
            count: inout Index<Element>.Count,
            _ body: (inout Span<Element>.Output) throws(Failure) -> R
        ) throws(Failure) -> R {
            precondition(
                count <= _capacity,
                "Storage.Contiguous.edit(count:_:): count exceeds capacity"
            )
            let buffer = unsafe UnsafeMutableBufferPointer(start: _base, count: Int(bitPattern: _capacity))
            var output = unsafe Span<Element>.Output(
                buffer: buffer,
                initializedCount: Int(bitPattern: count)
            )
            defer {
                let committed = unsafe output.finalize(for: buffer)
                output = Span<Element>.Output()
                count = Tagged<Element, Cardinal>(UInt(committed))
            }
            return try body(&output)
        }

        @inlinable
        public mutating func append<R: ~Copyable, Failure: Swift::Error>(
            count: inout Index<Element>.Count,
            addingCapacity budget: Index<Element>.Count,
            initializingWith body: (inout Span<Element>.Output) throws(Failure) -> R
        ) throws(Failure) -> R {
            let frontier = Int(bitPattern: count)
            let window = Int(bitPattern: budget)
            precondition(
                frontier + window <= Int(bitPattern: _capacity),
                "Storage.Contiguous.append(count:addingCapacity:initializingWith:): window exceeds capacity"
            )
            let buffer = unsafe UnsafeMutableBufferPointer(start: _base + frontier, count: window)
            var output = unsafe Span<Element>.Output(buffer: buffer, initializedCount: 0)
            defer {
                let committed = unsafe output.finalize(for: buffer)
                output = Span<Element>.Output()
                count = Tagged<Element, Cardinal>(UInt(frontier + committed))
            }
            return try body(&output)
        }
    }

    extension Storage.Contiguous: Store.Contiguous.`Protocol`
    where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {}
#endif
