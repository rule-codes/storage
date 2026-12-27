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
                guard let layout = Self._layout(count: count),
                    layout.size <= allocation.capacity,
                    layout.alignment.isAligned(allocation.base.bitPattern)
                else {
                    preconditionFailure("the allocation holds the header and the elements, aligned")
                }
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
                precondition(distance >= UInt(bitPattern: MemoryLayout<Header>.size))
                precondition(Self._fits(count: count, offset: offset, capacity: allocation.capacity))
                precondition(Memory.Alignment(of: Header.self).isAligned(base))
                precondition(Memory.Alignment(of: Element.self).isAligned(base &+ distance))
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
        internal static func _layout(count: Index<Element>.Count) -> Memory.Layout? {
            do throws(Memory.Layout.Error) {
                return try Memory.Layout(header: Header.self, element: Element.self, count: count)
            } catch {
                return nil
            }
        }

        @inlinable
        internal static func _fits(
            count: Index<Element>.Count,
            offset: Memory.Address.Count,
            capacity: Memory.Address.Count
        ) -> Bool {
            let stride = UInt(bitPattern: MemoryLayout<Element>.stride)
            let elements = UInt(bitPattern: Int(bitPattern: count)).multipliedReportingOverflow(by: stride)
            let size = UInt(bitPattern: Int(bitPattern: offset)).addingReportingOverflow(elements.partialValue)
            return !elements.overflow && !size.overflow
                && size.partialValue <= UInt(bitPattern: Int(bitPattern: capacity))
        }

        @inlinable
        internal static func _slots(
            behind base: UnsafeMutableRawPointer,
            offset: Memory.Address.Count,
            count: Index<Element>.Count
        ) -> UnsafeMutableBufferPointer<Element> {
            let distance = Int(bitPattern: offset)
            let first = unsafe (base + distance).assumingMemoryBound(to: Element.self)
            return unsafe UnsafeMutableBufferPointer(start: first, count: Int(bitPattern: count))
        }

        @inlinable
        internal var _region: (base: Memory.Address, pointer: UnsafeMutableRawPointer, capacity: Memory.Address.Count) {
            switch _allocation {
            case .some(let allocation): unsafe (allocation.base, allocation.pointer, allocation.capacity)
            case .none: preconditionFailure("the allocation was given up")
            }
        }

        @inlinable
        internal var _base: Memory.Address { unsafe _region.base }

        @inlinable
        internal var _pointer: UnsafeMutableRawPointer { unsafe _region.pointer }

        @inlinable
        internal var _header: UnsafeMutablePointer<Header> {
            unsafe _pointer.assumingMemoryBound(to: Header.self)
        }

        @inlinable
        internal var _elements: UnsafeMutableBufferPointer<Element> {
            unsafe Self._slots(behind: _pointer, offset: offset, count: count)
        }
    }

    extension Storage.Headed where Allocation: ~Copyable, Header: ~Copyable, Element: ~Copyable {

        @inlinable
        public init?<Failure: Swift::Error>(
            header: consuming Header,
            capacity: Index<Element>.Count,
            initializingWith body: (inout Span<Element>.Output) throws(Failure) -> Void
        ) throws(Failure) where Allocation: Memory.Growable {
            guard let layout = Self._layout(count: capacity) else { return nil }
            let allocation = Allocation(byteCount: layout.size, alignment: layout.alignment)
            let slots = unsafe Self._slots(behind: allocation.pointer, offset: layout.offset, count: capacity)
            var output = unsafe Span<Element>.Output(buffer: slots, initializedCount: 0)
            try body(&output)
            let initialized = unsafe output._committed(to: slots)
            unsafe allocation.pointer
                .assumingMemoryBound(to: Header.self)
                .initialize(to: header)
            self._allocation = consume allocation
            self._count = Index<Element>.Count(UInt(bitPattern: initialized))
            self.offset = layout.offset
        }

        @inlinable
        public var count: Index<Element>.Count { _count }

        @inlinable
        public var base: Memory.Address { _base }

        @unsafe
        @inlinable
        public mutating func restate(count: Index<Element>.Count) {
            precondition(Self._fits(count: count, offset: offset, capacity: unsafe _region.capacity))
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
