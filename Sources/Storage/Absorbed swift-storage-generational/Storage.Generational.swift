#if Generational
    public import Cardinal
    public import Index
    public import Memory
    public import Ordinal
    public import Store
    public import Tagged

    extension Storage where Allocation: Memory.Pooling, Allocation: ~Copyable {

        @safe
        @frozen
        public struct Generational<Element: ~Copyable>: ~Copyable {

            @usableFromInline
            internal var allocation: Allocation

            @usableFromInline
            internal let _slotCount: Int

            @usableFromInline
            internal var _tokens: Memory.Heap

            @usableFromInline
            internal var _count: Int

            @usableFromInline
            internal init(
                allocation: consuming Allocation,
                slotCount: Int
            ) {
                self.allocation = allocation
                self._slotCount = slotCount
                let tokenBytes = Memory.Address.Count(
                    _unchecked: Cardinal(UInt(bitPattern: slotCount &* MemoryLayout<Int>.stride))
                )

                let alignment = Memory.Alignment(of: Int.self)
                let tokens = Memory.Heap(byteCount: tokenBytes, alignment: alignment)

                unsafe UnsafeMutableRawPointer(unchecked: tokens.base).initializeMemory(
                    as: Int.self,
                    repeating: 0,
                    count: slotCount
                )
                self._tokens = tokens
                self._count = 0
            }

            deinit {
                var i = 0
                while i < _slotCount {
                    if _isOccupied(i) { unsafe _ptr(at: i).deinitialize(count: 1) }
                    i &+= 1
                }
            }
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        internal func _ptr(at i: Int) -> UnsafeMutablePointer<Element> {
            unsafe allocation.pointer(at: Index<Memory.Pool.Slot>(Ordinal(UInt(bitPattern: i))))
                .assumingMemoryBound(to: Element.self)
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        internal func _tokenPtr() -> UnsafeMutablePointer<Int> {
            unsafe UnsafeMutableRawPointer(unchecked: _tokens.base).assumingMemoryBound(to: Int.self)
        }

        @inlinable
        package var _tokenSpan: Swift::Span<Int> {
            @_lifetime(borrow self)
            get {
                let span = unsafe Swift::Span(_unsafeStart: _tokenPtr(), count: _slotCount)
                return unsafe _overrideLifetime(span, borrowing: self)
            }
        }

        @inlinable
        package var _indices: Swift::Range<Int> { 0..<_slotCount }

        @inlinable
        package func _holds(_ i: Int) -> Bool {
            i >= 0 && i < _slotCount && _isOccupied(i)
        }

        @inlinable
        @inline(__always)
        package func _token(_ i: Int) -> Int { _tokenSpan[i] }

        @inlinable
        package func _isOccupied(_ i: Int) -> Bool {
            _token(i) & 1 == 1
        }

        @inlinable
        package func _generation(_ i: Int) -> Int {
            _token(i) >> 1
        }

        @inlinable
        package mutating func _claim(_ i: Int) {
            unsafe _tokenPtr()[i] &+= 1
        }

        @inlinable
        package mutating func _release(_ i: Int) {
            unsafe _tokenPtr()[i] &+= 1
        }

        @inlinable
        package mutating func _clearForRetire(_ i: Int) {
            unsafe _tokenPtr()[i] &-= 1
        }

        @inlinable
        package mutating func _seedLedger(_ i: Int, token: Int) {
            unsafe _tokenPtr()[i] = token
        }

        @inlinable
        package func _handle(_ i: Int) -> Store.Generational.Handle {
            Store.Generational.Handle(
                index: Ordinal(UInt(bitPattern: i)),
                generation: Cardinal(UInt(bitPattern: _generation(i)))
            )
        }

        @inlinable
        package mutating func _allocate() -> Int {
            do throws(Memory.Pool.Error) {
                let i = Int(bitPattern: try allocation.allocate())
                if _indices.contains(i) { return i }
            } catch {}
            preconditionFailure("a slot is free")
        }

        @inlinable
        package mutating func _deallocate(_ i: Int) {
            do throws(Memory.Pool.Error) {
                try allocation.deallocate(at: Index<Memory.Pool.Slot>(Ordinal(UInt(bitPattern: i))))
            } catch {}
        }

        @inlinable
        package mutating func _allocateAll() {
            for _ in _indices { _ = _allocate() }
        }

        @inlinable
        package mutating func _deallocateVacant() {
            var i = _slotCount
            while i > 0 {
                i &-= 1
                if !_isOccupied(i) { _deallocate(i) }
            }
        }

        @inlinable
        @inline(__always)
        package mutating func _vacate(_ i: Int) -> Element {
            let element = unsafe _ptr(at: i).move()
            _release(i)
            _deallocate(i)
            _count &-= 1
            return element
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public var count: Tagged<Element, Cardinal> {
            Tagged<Element, Cardinal>(_unchecked: Cardinal(UInt(bitPattern: _count)))
        }

        @inlinable
        public var isEmpty: Bool { _count == 0 }

        @inlinable
        public var capacity: Tagged<Element, Cardinal> {
            Tagged<Element, Cardinal>(_unchecked: Cardinal(UInt(bitPattern: _slotCount)))
        }

        @inlinable
        public func contains(_ handle: Store.Generational.Handle) -> Bool {
            _holds(handle.index) && _generation(handle.index) == handle.generation
        }

        @inlinable
        public func handle(at index: Index<Element>) -> Store.Generational.Handle? {
            let i = Int(bitPattern: index)
            return _holds(i) ? _handle(i) : nil
        }

        @inlinable
        public subscript(_ handle: Store.Generational.Handle) -> Element {
            _read {
                precondition(contains(handle))
                let pointer = unsafe _ptr(at: handle.index)
                yield unsafe pointer.pointee
            }
            _modify {
                precondition(contains(handle))
                let pointer = unsafe _ptr(at: handle.index)
                yield unsafe &(pointer.pointee)
            }
        }
    }

    extension Storage.Generational
    where Allocation == Memory.Allocator<Memory.Heap>.Pool, Element: ~Copyable {

        @inlinable
        public init(slotCapacity: Tagged<Element, Cardinal>) throws(Memory.Pool.Error) {
            let slotCount = Int(bitPattern: slotCapacity)
            let slotSize = Swift::max(MemoryLayout<Element>.stride, MemoryLayout<Index<Memory.Pool.Slot>>.size)
            let bytes = slotSize.multipliedReportingOverflow(by: slotCount)
            guard slotCount > 0, !bytes.overflow else { throw .invalidCapacity }
            let alignment = Memory.Alignment(of: Element.self)
            let backing = Memory.Heap(
                byteCount: Memory.Address.Count(UInt(bitPattern: bytes.partialValue)),
                alignment: alignment
            )
            let pool = try Memory.Allocator<Memory.Heap>.Pool(
                carving: backing,
                slotSize: Memory.Address.Count(UInt(bitPattern: slotSize)),
                slotAlignment: alignment
            )
            self.init(allocation: pool, slotCount: slotCount)
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public mutating func insert(_ element: consuming Element) -> Store.Generational.Handle {
            let i = _allocate()
            unsafe _ptr(at: i).initialize(to: element)
            _claim(i)
            _count &+= 1
            return _handle(i)
        }

        @inlinable
        public mutating func remove(_ handle: Store.Generational.Handle) -> Element? {
            contains(handle) ? _vacate(handle.index) : nil
        }
    }

    extension Storage.Generational: Sendable
    where Allocation: ~Copyable & Sendable, Element: Sendable {}

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public mutating func removeAll() {
            for i in _indices where _isOccupied(i) { _ = _vacate(i) }
        }
    }

    extension Storage.Generational
    where Allocation == Memory.Allocator<Memory.Heap>.Pool, Element: Copyable {

        @inlinable
        public borrowing func clone() -> Self {
            var fresh: Self
            do throws(Memory.Pool.Error) {
                fresh = try Self(slotCapacity: capacity)
            } catch {
                preconditionFailure("the capacity made a pool before")
            }
            fresh._allocateAll()
            for i in _indices {
                let token = _token(i)
                fresh._seedLedger(i, token: token)
                if token & 1 == 1 {
                    unsafe fresh._ptr(at: i).initialize(to: unsafe _ptr(at: i).pointee)
                }
            }
            fresh._deallocateVacant()
            fresh._count = _count
            return fresh
        }
    }

    extension Storage.Generational
    where Allocation == Memory.Allocator<Memory.Heap>.Pool, Element: ~Copyable {

        @inlinable
        public mutating func reserve(minimum slotCapacity: Tagged<Element, Cardinal>) throws(Memory.Pool.Error) {
            guard slotCapacity > capacity else { return }
            var fresh = try Self(slotCapacity: slotCapacity)
            fresh._allocateAll()
            for i in _indices {
                let token = _token(i)
                fresh._seedLedger(i, token: token)
                if token & 1 == 1 {
                    unsafe fresh._ptr(at: i).initialize(to: unsafe _ptr(at: i).move())
                    _clearForRetire(i)
                }
            }
            fresh._deallocateVacant()
            fresh._count = _count
            _count = 0

            self = fresh
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public func forEach(_ body: (borrowing Element) -> Void) {
            var i = 0
            while i < _slotCount {
                if _isOccupied(i) {
                    let pointer = unsafe _ptr(at: i)
                    body(unsafe pointer.pointee)
                }
                i &+= 1
            }
        }
    }
#endif
