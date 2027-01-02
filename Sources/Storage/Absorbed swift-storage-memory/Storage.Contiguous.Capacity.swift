#if Memory
    public import Cardinal
    public import Index
    public import Memory
    import Store
    public import Tagged

    @_documentation(visibility: public)
    @frozen
    public struct __StorageContiguousCapacity<Element: ~Copyable>: Equatable, Hashable {

        public let count: Tagged<Element, Cardinal>

        @inlinable
        internal init(fitting count: Tagged<Element, Cardinal>) {
            self.count = count
        }
    }

    extension Storage.Contiguous where Allocation: ~Copyable, Element: ~Copyable {

        public typealias Capacity = __StorageContiguousCapacity<Element>
    }

    extension __StorageContiguousCapacity where Element: ~Copyable {

        public typealias Error = __StorageContiguousError

        @inlinable
        internal static var most: Tagged<Element, Cardinal> {
            Tagged<Element, Cardinal>(UInt(Int.max) / UInt(MemoryLayout<Element>.stride))
        }

        @inlinable
        public init(_ count: Tagged<Element, Cardinal>) throws(Error) {
            guard count <= Self.most else {
                throw .overflow(capacity: Int(bitPattern: count), stride: MemoryLayout<Element>.stride)
            }
            self.init(fitting: count)
        }

        @inlinable
        public init(clamping count: Tagged<Element, Cardinal>) {
            self.init(fitting: Swift::min(count, Self.most))
        }

        @inlinable
        internal var size: Memory.Address.Count {
            Memory.Address.Count(UInt(bitPattern: Int(bitPattern: count)) &* UInt(MemoryLayout<Element>.stride))
        }
    }
#endif
