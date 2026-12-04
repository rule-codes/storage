#if Memory
    public import Cardinal
    public import Memory
    public import Span
    public import Store
    public import Tagged

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @inlinable
        package func _requirePrefixShapedLedger(_ function: StaticString = #function) {
            precondition(
                _initialization.isPrefixShaped,
                "\(function): requires a prefix-shaped ledger ([0, count)); the current ledger is "
                    + "wrapped or offset — a composing discipline synced a non-prefix shape "
                    + "(e.g. Buffer.Ring) and must not use this accessor"
            )
        }

        @inlinable
        public var span: Swift::Span<Element> {
            @_lifetime(borrow self)
            get {
                _requirePrefixShapedLedger()
                let span = unsafe Swift::Span(
                    _unsafeStart: _base,
                    count: Int(bitPattern: count.underlying.rawValue)
                )
                return unsafe _overrideLifetime(span, borrowing: self)
            }
        }

        @inlinable
        public var mutableSpan: Span<Element>.Mutable {
            @_lifetime(&self)
            mutating get {
                _requirePrefixShapedLedger()
                let span = unsafe Span<Element>.Mutable(
                    _unsafeStart: _base,
                    count: Int(bitPattern: count.underlying.rawValue)
                )
                return unsafe _overrideLifetime(span, mutating: &self)
            }
        }

        @inlinable
        public var output: Span<Element>.Output {
            @_lifetime(&self)
            _modify {
                _requirePrefixShapedLedger()
                let cap = Int(bitPattern: _capacity.underlying.rawValue)
                var output = unsafe Span<Element>.Output(
                    buffer: unsafe UnsafeMutableBufferPointer(start: _base, count: cap),
                    initializedCount: Int(bitPattern: count.underlying.rawValue)
                )
                defer {
                    let committed = unsafe output.finalize(
                        for: unsafe UnsafeMutableBufferPointer(start: _base, count: cap)
                    )
                    output = Span<Element>.Output()
                    _initialization = .linear(count: Tagged<Element, Cardinal>(UInt(committed)))
                }
                yield &output
            }
            @_lifetime(borrow self)
            _read {
                _requirePrefixShapedLedger()
                let cap = Int(bitPattern: _capacity.underlying.rawValue)
                var output = unsafe Span<Element>.Output(
                    buffer: unsafe UnsafeMutableBufferPointer(start: _base, count: cap),
                    initializedCount: Int(bitPattern: count.underlying.rawValue)
                )
                defer {
                    _ = unsafe output.finalize(
                        for: unsafe UnsafeMutableBufferPointer(start: _base, count: cap)
                    )
                    output = Span<Element>.Output()
                }
                yield output
            }
        }

        @available(*, deprecated, renamed: "output")
        @inlinable
        public var outputSpan: Span<Element>.Output {
            @_lifetime(&self)
            _modify {
                yield &output
            }
            @_lifetime(borrow self)
            _read {
                yield output
            }
        }

        @inlinable
        public mutating func append<R: ~Copyable, Failure: Swift::Error>(
            addingCapacity budget: Tagged<Element, Cardinal>,
            initializingWith body: (inout Span<Element>.Output) throws(Failure) -> R
        ) throws(Failure) -> R {
            _requirePrefixShapedLedger()
            let frontier = Int(bitPattern: count.underlying.rawValue)
            let window = Int(bitPattern: budget.underlying.rawValue)
            precondition(
                frontier + window <= Int(bitPattern: _capacity.underlying.rawValue),
                "Storage.Contiguous.append(addingCapacity:initializingWith:): window exceeds capacity"
            )
            let start = unsafe _base + frontier
            var output = unsafe Span<Element>.Output(
                buffer: unsafe UnsafeMutableBufferPointer(start: start, count: window),
                initializedCount: 0
            )
            defer {
                let committed = unsafe output.finalize(
                    for: unsafe UnsafeMutableBufferPointer(start: start, count: window)
                )
                output = Span<Element>.Output()
                _initialization = .linear(count: Tagged<Element, Cardinal>(UInt(frontier + committed)))
            }
            return try body(&output)
        }

        @available(*, deprecated, renamed: "append(addingCapacity:initializingWith:)")
        @inlinable
        public mutating func withOutputSpan<R: ~Copyable, Failure: Swift::Error>(
            addingCapacity budget: Tagged<Element, Cardinal>,
            _ body: (inout Span<Element>.Output) throws(Failure) -> R
        ) throws(Failure) -> R {
            try append(addingCapacity: budget, initializingWith: body)
        }
    }

    extension Storage.Contiguous: Span.`Protocol`
    where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {}

    extension Storage.Contiguous
    where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @_lifetime(&self)
        @inlinable
        public mutating func mutableSpan(count: Tagged<Element, Cardinal>) -> Span<Element>.Mutable {
            _requirePrefixShapedLedger()
            precondition(
                count <= _capacity,
                "Storage.Contiguous.mutableSpan(count:): count exceeds capacity"
            )
            let span = unsafe Span<Element>.Mutable(
                _unsafeStart: _base,
                count: Int(bitPattern: count.underlying.rawValue)
            )
            return unsafe _overrideLifetime(span, mutating: &self)
        }
    }
#endif
