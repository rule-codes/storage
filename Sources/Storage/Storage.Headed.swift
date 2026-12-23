#if Memory
    public import Index
    public import Memory
    public import Span

    extension Storage where Allocation: Memory.Region & ~Copyable {

        @safe
        @frozen
        public struct Headed<Header: ~Copyable, Element: ~Copyable>: ~Copyable {

            @usableFromInline
            internal var _allocation: Allocation?

            public let count: Index<Element>.Count

            @unsafe
            @inlinable
            public init(adopting allocation: consuming Allocation, count: Index<Element>.Count) {
                let layout = Self._layout(count: count)
                precondition(layout.size <= allocation.capacity)
                precondition(layout.alignment.isAligned(allocation.base.bitPattern))
                self._allocation = consume allocation
                self.count = count
            }

            @inlinable
            deinit {
                if _allocation == nil { return }
                _ = unsafe _elements.deinitialize()
                unsafe _header.deinitialize(count: 1)
            }
        }
    }

    extension Storage.Headed where Allocation: ~Copyable, Header: ~Copyable, Element: ~Copyable {

        @inlinable
        internal static func _layout(count: Index<Element>.Count) -> Memory.Layout {
            do throws(Memory.Layout.Error) {
                return try Memory.Layout(header: Header.self, element: Element.self, count: count)
            } catch {
                preconditionFailure("the elements do not fit in the address space")
            }
        }

        @inlinable
        internal static func _slots(
            behind base: Memory.Address,
            count: Index<Element>.Count
        ) -> UnsafeMutableBufferPointer<Element> {
            let offset = Int(bitPattern: _layout(count: .zero).offset)
            let first = unsafe (UnsafeMutableRawPointer(base) + offset).assumingMemoryBound(to: Element.self)
            return unsafe UnsafeMutableBufferPointer(start: first, count: Int(bitPattern: count))
        }

        @inlinable
        internal var _base: Memory.Address {
            switch _allocation {
            case .some(let allocation): allocation.base
            case .none: preconditionFailure("the allocation was given up")
            }
        }

        @inlinable
        internal var _header: UnsafeMutablePointer<Header> {
            unsafe UnsafeMutableRawPointer(_base).assumingMemoryBound(to: Header.self)
        }

        @inlinable
        internal var _elements: UnsafeMutableBufferPointer<Element> {
            unsafe Self._slots(behind: _base, count: count)
        }
    }

    extension Storage.Headed where Allocation: ~Copyable, Header: ~Copyable, Element: ~Copyable {

        @inlinable
        public init<Failure: Swift::Error>(
            header: consuming Header,
            count: Index<Element>.Count,
            initializingWith body: (inout Span<Element>.Output) throws(Failure) -> Void
        ) throws(Failure) where Allocation: Memory.Growable {
            let layout = Self._layout(count: count)
            let allocation = Allocation(byteCount: layout.size, alignment: layout.alignment)
            let slots = unsafe Self._slots(behind: allocation.base, count: count)
            var output = unsafe Span<Element>.Output(buffer: slots, initializedCount: 0)
            try body(&output)
            let initialized = unsafe output.finalize(for: slots)
            precondition(initialized == slots.count, "every element is initialized")
            unsafe UnsafeMutableRawPointer(allocation.base)
                .assumingMemoryBound(to: Header.self)
                .initialize(to: header)
            unsafe self.init(adopting: allocation, count: count)
        }

        @unsafe
        @inlinable
        public consuming func take() -> Allocation {
            guard let allocation = _allocation.take() else {
                preconditionFailure("the allocation was given up")
            }
            return allocation
        }
    }

    extension Storage.Headed where Allocation: ~Copyable, Header: ~Copyable, Element: ~Copyable {

        @inlinable
        public var header: Header {
            _read { yield unsafe _header.pointee }
            _modify { yield &(unsafe _header.pointee) }
        }

        @inlinable
        public var span: Swift::Span<Element> {
            @_lifetime(borrow self)
            borrowing get {
                let span = unsafe Swift::Span(_unsafeElements: _elements)
                return unsafe _overrideLifetime(span, borrowing: self)
            }
        }

        @inlinable
        public var mutableSpan: Span<Element>.Mutable {
            @_lifetime(&self)
            mutating get {
                let span = unsafe Span<Element>.Mutable(_unsafeElements: _elements)
                return unsafe _overrideLifetime(span, mutating: &self)
            }
        }
    }

    extension Storage.Headed: Sendable
    where Allocation: ~Copyable & Sendable, Header: ~Copyable & Sendable, Element: ~Copyable & Sendable {}
#endif
