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
            internal var allocation: Allocation

            @inlinable
            public init(allocation: consuming Allocation) {
                self.allocation = allocation
            }
        }
    }

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @inlinable
        package var _base: UnsafeMutablePointer<Element> {
            unsafe allocation.pointer.assumingMemoryBound(to: Element.self)
        }

        @inlinable
        package func _ptr(at slot: Index<Element>) -> UnsafeMutablePointer<Element> {
            let offset = Self._number(slot)
            precondition(UInt(bitPattern: offset) < UInt(bitPattern: Self._number(capacity)))
            return unsafe _base + offset
        }

        @unsafe
        @inlinable
        package func _ptr(
            at slot: Index<Element>,
            below count: Index<Element>.Count
        ) -> UnsafeMutablePointer<Element> {
            let offset = Self._number(slot)
            precondition(UInt(bitPattern: offset) < UInt(bitPattern: Self._number(count)))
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
        package func _slots(_ range: Swift::Range<Index<Element>>) -> UnsafeMutableBufferPointer<Element> {
            let lower = Self._number(range.lowerBound)
            let count = Self._number(range.upperBound) &- lower
            return count == 0
                ? unsafe UnsafeMutableBufferPointer(start: nil, count: 0)
                : unsafe _slots(from: lower, count: count)
        }

        @inlinable
        package func _slots(first count: Index<Element>.Count) -> UnsafeMutableBufferPointer<Element> {
            let length = Self._number(count)
            precondition(length >= 0 && length <= Self._number(capacity))
            return unsafe UnsafeMutableBufferPointer(start: _base, count: length)
        }

        @inlinable
        package func _slots(from lower: Int, count: Int) -> UnsafeMutableBufferPointer<Element> {
            let end = UInt(bitPattern: lower) &+ UInt(bitPattern: count)
            precondition(lower | count >= 0 && end <= UInt(bitPattern: Self._number(capacity)))
            return unsafe UnsafeMutableBufferPointer(start: _base + lower, count: count)
        }
    }

    extension Storage.Contiguous where Allocation: Memory.Region & ~Copyable, Element: ~Copyable {

        @inlinable
        public var capacity: Tagged<Element, Cardinal> {
            let bytes = UInt(bitPattern: Int(bitPattern: allocation.capacity))
            return Tagged<Element, Cardinal>(bytes / UInt(MemoryLayout<Element>.stride))
        }
    }

    extension Storage.Contiguous where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public init<Resource: Memory.Growable & ~Copyable>(
            minimumCapacity: Self.Capacity
        ) where Allocation == Memory.Allocator<Resource> {
            let alignment = Memory.Alignment(of: Element.self)
            self.init(allocation: Memory.Allocator(Resource(byteCount: minimumCapacity.size, alignment: alignment)))
        }

        @inlinable
        public init<Resource: Memory.Growable & ~Copyable>(
            minimumCapacity: Tagged<Element, Cardinal>
        ) throws(Self.Error) where Allocation == Memory.Allocator<Resource> {
            self.init(minimumCapacity: try Self.Capacity(minimumCapacity))
        }
    }

    extension Storage.Contiguous where Allocation: ~Copyable, Element: Copyable {

        @unsafe
        @inlinable
        public borrowing func copy<Resource: Memory.Growable & ~Copyable>(
            _ initialization: Store.Initialization<Element>
        ) -> Self
        where Allocation == Memory.Allocator<Resource> {
            let alignment = Memory.Alignment(of: Element.self)
            let resource = Resource(byteCount: allocation.capacity, alignment: alignment)
            let out = Self(allocation: Memory.Allocator(resource))
            initialization.forEach { range in
                _ = unsafe out._slots(range).initialize(fromContentsOf: _slots(range))
            }
            return out
        }
    }

    extension Storage.Contiguous: Sendable
    where Allocation: ~Copyable & Sendable, Element: ~Copyable & Sendable {}

    extension Storage.Contiguous: Swift.Equatable where Allocation: Swift.Equatable, Element: Swift.Equatable {}
    extension Storage.Contiguous: Swift.Hashable where Allocation: Swift.Hashable, Element: Swift.Hashable {}
#endif
