#if Memory
    public import Ordinal
    public import Cardinal
    public import Index
    public import Memory
    public import Store
    public import Tagged

    extension Storage where Allocation: Memory.Region & ~Copyable {

        @safe
        @frozen
        public struct Contiguous<Element: ~Copyable>: ~Copyable {

            @usableFromInline
            internal var _capacity: Tagged<Element, Cardinal>

            @usableFromInline
            internal var _initialization: Store.Initialization<Element>

            @usableFromInline
            internal var allocation: Allocation

            @inlinable
            public init(
                allocation: consuming Allocation,
                capacity: Tagged<Element, Cardinal>,
                initialization: Store.Initialization<Element> = .empty
            ) {
                self.allocation = allocation
                self._capacity = capacity
                self._initialization = initialization
            }

            deinit {
                switch _initialization {
                case .empty:
                    break

                case .one(let range):
                    unsafe _slots(range).deinitialize()

                case .two(let first, let second):
                    unsafe _slots(first).deinitialize()
                    unsafe _slots(second).deinitialize()
                }
            }
        }
    }

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @inlinable
        package var _base: UnsafeMutablePointer<Element> {
            unsafe UnsafeMutableRawPointer(allocation.base).assumingMemoryBound(to: Element.self)
        }

        @inlinable
        package func _ptr(at slot: Index<Element>) -> UnsafeMutablePointer<Element> {
            let offset = Self._number(slot)
            precondition(
                offset >= 0 && offset < Self._number(_capacity),
                "Storage.Contiguous: slot is outside the capacity"
            )
            return unsafe _base + offset
        }

        @inlinable
        package static func _number(_ slot: Index<Element>) -> Int {
            Int(bitPattern: slot)
        }

        @inlinable
        package static func _number(_ count: Index<Element>.Count) -> Int {
            Int(bitPattern: count)
        }

        @inlinable
        package var _initialized: Int {
            switch _initialization {
            case .empty:
                return 0

            case .one(let range):
                return Self._length(range)

            case .two(let first, let second):
                return Self._length(first) + Self._length(second)
            }
        }

        @inlinable
        package static func _length(_ range: Swift::Range<Index<Element>>) -> Int {
            _number(range.upperBound) - _number(range.lowerBound)
        }

        @inlinable
        package static func _prefix(_ length: Int) -> Store.Initialization<Element> {
            guard length > 0 else { return .empty }
            return unsafe .one(
                Swift::Range(
                    uncheckedBounds: (
                        lower: Index<Element>(_unchecked: Ordinal(UInt(0))),
                        upper: Index<Element>(_unchecked: Ordinal(UInt(bitPattern: length)))
                    )
                )
            )
        }

        @inlinable
        package func _slots(_ range: Swift::Range<Index<Element>>) -> UnsafeMutableBufferPointer<Element> {
            let lower = Self._number(range.lowerBound)
            let upper = Self._number(range.upperBound)
            precondition(
                lower == upper || upper <= Self._number(_capacity),
                "Storage.Contiguous: slot is outside the capacity"
            )
            return unsafe UnsafeMutableBufferPointer(start: _base + lower, count: upper - lower)
        }

        @inlinable
        package func _slots(first count: Index<Element>.Count) -> UnsafeMutableBufferPointer<Element> {
            let length = Self._number(count)
            precondition(
                length <= Self._number(_capacity),
                "Storage.Contiguous: slot is outside the capacity"
            )
            return unsafe UnsafeMutableBufferPointer(start: _base, count: length)
        }
    }

    extension Storage.Contiguous where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public var capacity: Tagged<Element, Cardinal> { _capacity }

        @inlinable
        public var count: Tagged<Element, Cardinal> { _initialization.count }

        @inlinable
        public var isEmpty: Bool { _initialization.isEmpty }

        @inlinable
        public var initialization: Store.Initialization<Element> {
            get { _initialization }
            set { _initialization = newValue }
        }
    }

    extension Storage.Contiguous where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public static func create<Resource: Memory.Growable & ~Copyable>(
            minimumCapacity: Tagged<Element, Cardinal>
        ) -> Self where Allocation == Memory.Allocator<Resource> {
            do {
                return try Self(minimumCapacity: minimumCapacity)
            } catch {
                preconditionFailure(
                    "Storage.Contiguous capacity \(minimumCapacity) * stride \(MemoryLayout<Element>.stride) overflows the byte-count domain"
                )
            }
        }

        @inlinable
        public init<Resource: Memory.Growable & ~Copyable>(
            minimumCapacity: Tagged<Element, Cardinal>
        ) throws(Self.Error) where Allocation == Memory.Allocator<Resource> {
            let capacity = Int(bitPattern: minimumCapacity)
            let (capacityInBytes, overflowed) = capacity.multipliedReportingOverflow(
                by: MemoryLayout<Element>.stride
            )
            guard capacity >= 0, !overflowed else {
                throw .overflow(capacity: capacity, stride: MemoryLayout<Element>.stride)
            }
            let byteCount = Memory.Address.Count(UInt(capacityInBytes))

            let alignment: Memory.Alignment
            do throws(Memory.Alignment.Error) {
                alignment = try Memory.Alignment(Cardinal(UInt(clamping: MemoryLayout<Element>.alignment)))
            } catch {
                preconditionFailure("Natural alignment of a Swift type is a valid alignment: \(error)")
            }
            let allocation = Memory.Allocator(Resource(byteCount: byteCount, alignment: alignment))
            self.init(allocation: allocation, capacity: minimumCapacity)
        }
    }

    extension Storage.Contiguous where Allocation: ~Copyable, Element: Copyable {

        @inlinable
        public borrowing func copy<Resource: Memory.Growable & ~Copyable>() -> Self
        where Allocation == Memory.Allocator<Resource> {
            var out = Self.create(minimumCapacity: _capacity)
            switch _initialization {
            case .empty:
                break

            case .one(let range):
                _ = unsafe out._slots(range).initialize(fromContentsOf: _slots(range))

            case .two(let first, let second):
                _ = unsafe out._slots(first).initialize(fromContentsOf: _slots(first))
                _ = unsafe out._slots(second).initialize(fromContentsOf: _slots(second))
            }
            out._initialization = _initialization
            return out
        }
    }

    extension Storage.Contiguous: Sendable
    where Allocation: ~Copyable & Sendable, Element: ~Copyable & Sendable {}
#endif
