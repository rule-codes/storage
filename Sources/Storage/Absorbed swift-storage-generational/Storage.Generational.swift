#if Generational
    public import Cardinal
    public import Index
    public import Memory
    public import Ordinal
    public import Standard_Library_Extensions_Span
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
                    _unchecked: Cardinal(UInt(slotCount * MemoryLayout<Int>.stride))
                )

                let alignment: Memory.Alignment
                do throws(Memory.Alignment.Error) {
                    alignment = try Memory.Alignment(Cardinal(UInt(clamping: MemoryLayout<Int>.alignment)))
                } catch {
                    preconditionFailure("Natural alignment of a Swift type is a valid alignment: \(error)")
                }
                let tokens = Memory.Heap(byteCount: tokenBytes, alignment: alignment)

                unsafe UnsafeMutableRawPointer(tokens.base).initializeMemory(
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

        @usableFromInline
        internal func _ptr(at i: Int) -> UnsafeMutablePointer<Element> {
            unsafe allocation.pointer(at: Index<Memory.Pool.Slot>(Ordinal(UInt(i))))
                .assumingMemoryBound(to: Element.self)
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @usableFromInline
        internal func _tokenPtr() -> UnsafeMutablePointer<Int> {
            unsafe UnsafeMutableRawPointer(_tokens.base).assumingMemoryBound(to: Int.self)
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
        package var _tokenMutableSpan: Span<Int>.Mutable {
            @_lifetime(&self)
            mutating get {
                let span = unsafe Span<Int>.Mutable(_unsafeStart: _tokenPtr(), count: _slotCount)
                return unsafe _overrideLifetime(span, mutating: &self)
            }
        }

        @inlinable
        package func _isOccupied(_ i: Int) -> Bool {
            _tokenSpan[i] & 1 == 1
        }

        @inlinable
        package func _generation(_ i: Int) -> Int {
            _tokenSpan[i] >> 1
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
        package mutating func _seedLedger(_ i: Int, occupied: Bool, generation: Int) {
            unsafe _tokenPtr()[i] = (generation << 1) | (occupied ? 1 : 0)
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public var count: Tagged<Element, Cardinal> {
            Tagged<Element, Cardinal>(_unchecked: Cardinal(UInt(_count)))
        }

        @inlinable
        public var isEmpty: Bool { _count == 0 }

        @inlinable
        public var capacity: Tagged<Element, Cardinal> {
            Tagged<Element, Cardinal>(_unchecked: Cardinal(UInt(_slotCount)))
        }

        @inlinable
        public func contains(_ handle: Store.Generational.Handle) -> Bool {
            handle.index >= 0
                && handle.index < _slotCount
                && _isOccupied(handle.index)
                && _generation(handle.index) == handle.generation
        }

        @inlinable
        public func handle(at index: Index<Element>) -> Store.Generational.Handle? {
            let i = Int(bitPattern: index)
            guard i >= 0, i < _slotCount, _isOccupied(i) else { return nil }
            return Store.Generational.Handle(index: Ordinal(UInt(bitPattern: i)), generation: Cardinal(UInt(bitPattern: _generation(i))))
        }

        @inlinable
        public subscript(_ handle: Store.Generational.Handle) -> Element {
            _read {
                precondition(contains(handle), "Storage.Generational: stale or invalid handle")
                let pointer = unsafe _ptr(at: handle.index)
                yield unsafe pointer.pointee
            }
            _modify {
                precondition(contains(handle), "Storage.Generational: stale or invalid handle")
                let pointer = unsafe _ptr(at: handle.index)
                yield unsafe &(pointer.pointee)
            }
        }
    }

    extension Storage.Generational
    where Allocation == Memory.Allocator<Memory.Heap>.Pool, Element: ~Copyable {

        @inlinable
        public static func create(slotCapacity: Tagged<Element, Cardinal>) -> Self {
            precondition(slotCapacity > .zero, "Storage.Generational: capacity must be positive")
            let slotCount = Int(bitPattern: slotCapacity)
            let elementStride = MemoryLayout<Element>.stride
            let minSlot = MemoryLayout<Index<Memory.Pool.Slot>>.size
            let slotSizeBytes = Swift::max(elementStride, minSlot)
            let slotSize = Memory.Address.Count(_unchecked: Cardinal(UInt(slotSizeBytes)))

            let alignment: Memory.Alignment
            do throws(Memory.Alignment.Error) {
                alignment = try Memory.Alignment(Cardinal(UInt(clamping: MemoryLayout<Element>.alignment)))
            } catch {
                preconditionFailure("Natural alignment of a Swift type is a valid alignment: \(error)")
            }
            let backingByteCount = Memory.Address.Count(
                _unchecked: Cardinal(UInt(slotSizeBytes * slotCount))
            )
            let backing = Memory.Heap(byteCount: backingByteCount, alignment: alignment)
            let pool: Memory.Allocator<Memory.Heap>.Pool
            do throws(Memory.Pool.Error) {
                pool = try Memory.Allocator<Memory.Heap>.Pool(
                    carving: backing,
                    slotSize: slotSize,
                    slotAlignment: alignment
                )
            } catch {
                preconditionFailure("Carving the backing region into slots cannot fail: \(error)")
            }
            return Self(allocation: pool, slotCount: slotCount)
        }
    }

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public mutating func insert(_ element: consuming Element) -> Store.Generational.Handle {
            precondition(_count < _slotCount, "Storage.Generational.insert: every slot is occupied; reserve(minimum:) first")
            let slot: Index<Memory.Pool.Slot>
            do throws(Memory.Pool.Error) {
                slot = try allocation.allocate()
            } catch {
                preconditionFailure("Slot bookkeeping invariant violated: \(error)")
            }
            let n = Int(bitPattern: slot)
            unsafe _ptr(at: n).initialize(to: element)
            _claim(n)
            _count &+= 1
            return Store.Generational.Handle(index: Ordinal(UInt(bitPattern: n)), generation: Cardinal(UInt(bitPattern: _generation(n))))
        }

        @inlinable
        public mutating func remove(_ handle: Store.Generational.Handle) -> Element? {
            guard contains(handle) else { return nil }
            let element = unsafe _ptr(at: handle.index).move()
            _release(handle.index)
            let slot = Index<Memory.Pool.Slot>(Ordinal(UInt(handle.index)))

            do throws(Memory.Pool.Error) {
                try allocation.deallocate(at: slot)
            } catch {
                preconditionFailure("Slot bookkeeping invariant violated: \(error)")
            }
            _count &-= 1
            return element
        }
    }

    extension Storage.Generational: Sendable
    where Allocation: ~Copyable & Sendable, Element: Sendable {}

    extension Storage.Generational where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public mutating func removeAll() {
            var i = 0
            while i < _slotCount {
                if _isOccupied(i) {
                    unsafe _ptr(at: i).deinitialize(count: 1)
                    _release(i)
                    let slot = Index<Memory.Pool.Slot>(Ordinal(UInt(i)))

                    do throws(Memory.Pool.Error) {
                        try allocation.deallocate(at: slot)
                    } catch {
                        preconditionFailure("Slot bookkeeping invariant violated: \(error)")
                    }
                }
                i &+= 1
            }
            _count = 0
        }
    }

    extension Storage.Generational
    where Allocation == Memory.Allocator<Memory.Heap>.Pool, Element: Copyable {

        @inlinable
        public borrowing func clone() -> Self {
            var fresh = Self.create(slotCapacity: capacity)
            var claimed = 0
            while claimed < _slotCount {

                do throws(Memory.Pool.Error) {
                    _ = try fresh.allocation.allocate()
                } catch {
                    preconditionFailure("Slot bookkeeping invariant violated: \(error)")
                }
                claimed &+= 1
            }

            var i = 0
            while i < _slotCount {
                let occupied = _isOccupied(i)
                if occupied {
                    unsafe fresh._ptr(at: i).initialize(to: unsafe _ptr(at: i).pointee)
                }
                fresh._seedLedger(i, occupied: occupied, generation: _generation(i))
                i &+= 1
            }

            var j = _slotCount
            while j > 0 {
                j &-= 1
                if fresh._isOccupied(j) { continue }
                let slot = Index<Memory.Pool.Slot>(Ordinal(UInt(j)))

                do throws(Memory.Pool.Error) {
                    try fresh.allocation.deallocate(at: slot)
                } catch {
                    preconditionFailure("Slot bookkeeping invariant violated: \(error)")
                }
            }
            fresh._count = _count
            return fresh
        }
    }

    extension Storage.Generational
    where Allocation == Memory.Allocator<Memory.Heap>.Pool, Element: ~Copyable {

        @inlinable
        public mutating func reserve(minimum slotCapacity: Tagged<Element, Cardinal>) {
            guard slotCapacity > capacity else { return }
            let targetCount = Int(bitPattern: slotCapacity)
            var fresh = Self.create(slotCapacity: slotCapacity)

            var claimed = 0
            while claimed < targetCount {

                do throws(Memory.Pool.Error) {
                    _ = try fresh.allocation.allocate()
                } catch {
                    preconditionFailure("Slot bookkeeping invariant violated: \(error)")
                }
                claimed &+= 1
            }

            var i = 0
            while i < _slotCount {
                let occupied = _isOccupied(i)
                if occupied {
                    unsafe fresh._ptr(at: i).initialize(to: unsafe _ptr(at: i).move())
                    _clearForRetire(i)
                }
                fresh._seedLedger(i, occupied: occupied, generation: _generation(i))
                i &+= 1
            }

            var j = targetCount
            while j > 0 {
                j &-= 1
                if j < _slotCount && fresh._isOccupied(j) { continue }
                let slot = Index<Memory.Pool.Slot>(Ordinal(UInt(j)))

                do throws(Memory.Pool.Error) {
                    try fresh.allocation.deallocate(at: slot)
                } catch {
                    preconditionFailure("Slot bookkeeping invariant violated: \(error)")
                }
            }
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
