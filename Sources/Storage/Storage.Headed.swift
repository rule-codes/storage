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

            @usableFromInline
            internal var _count: Index<Element>.Count

            public let offset: Memory.Address.Count

            @unsafe
            @inlinable
            public init(adopting allocation: consuming Allocation, count: Index<Element>.Count) {
                let layout = Self._layout(count: count)
                precondition(layout.size <= allocation.capacity)
                precondition(layout.alignment.isAligned(allocation.base.bitPattern))
                self._allocation = consume allocation
                self._count = count
                self.offset = layout.offset
            }

            @unsafe
            @inlinable
            public init(
                adopting allocation: consuming Allocation,
                count: Index<Element>.Count,
                offset: Memory.Address.Count
            ) {
                let base = allocation.base.bitPattern
                let distance = UInt(bitPattern: Int(bitPattern: offset))
                precondition(Int(bitPattern: offset) >= MemoryLayout<Header>.size)
                precondition(Self._fits(count: count, offset: offset, capacity: allocation.capacity))
                precondition(Memory.Alignment(of: Header.self).isAligned(base))
                precondition(Memory.Alignment(of: Element.self).isAligned(base + distance))
                self._allocation = consume allocation
                self._count = count
                self.offset = offset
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
        internal static func _fits(
            count: Index<Element>.Count,
            offset: Memory.Address.Count,
            capacity: Memory.Address.Count
        ) -> Bool {
            let elements = Int(bitPattern: count).multipliedReportingOverflow(by: MemoryLayout<Element>.stride)
            let size = Int(bitPattern: offset).addingReportingOverflow(elements.partialValue)
            return !elements.overflow && !size.overflow && size.partialValue >= 0
                && size.partialValue <= Int(bitPattern: capacity)
        }

        @inlinable
        internal static func _slots(
            behind base: Memory.Address,
            offset: Memory.Address.Count,
            count: Index<Element>.Count
        ) -> UnsafeMutableBufferPointer<Element> {
            let distance = Int(bitPattern: offset)
            let first = unsafe (UnsafeMutableRawPointer(base) + distance).assumingMemoryBound(to: Element.self)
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
            unsafe Self._slots(behind: _base, offset: offset, count: count)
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
            let slots = unsafe Self._slots(behind: allocation.base, offset: layout.offset, count: count)
            var output = unsafe Span<Element>.Output(buffer: slots, initializedCount: 0)
            try body(&output)
            let initialized = unsafe output.finalize(for: slots)
            precondition(initialized == slots.count, "every element is initialized")
            unsafe UnsafeMutableRawPointer(allocation.base)
                .assumingMemoryBound(to: Header.self)
                .initialize(to: header)
            unsafe self.init(adopting: allocation, count: count)
        }

        @inlinable
        public var count: Index<Element>.Count { _count }

        @inlinable
        public var base: Memory.Address { _base }

        @unsafe
        @inlinable
        public mutating func restate(count: Index<Element>.Count) {
            switch _allocation {
            case .some(let allocation):
                precondition(Self._fits(count: count, offset: offset, capacity: allocation.capacity))

            case .none: preconditionFailure("the allocation was given up")
            }
            self._count = count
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
