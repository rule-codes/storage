#if Generational
    public import Index
    public import Ordinal
    public import Store

    extension Storage.Generational: Store.`Protocol`
    where Allocation: ~Copyable, Element: ~Copyable {

        @inlinable
        public subscript(slot: Index<Element>) -> Element {
            _read {
                let i = Int(bitPattern: slot)
                precondition(_holds(i))
                let pointer = unsafe _ptr(at: i)
                yield unsafe pointer.pointee
            }
            _modify {
                let i = Int(bitPattern: slot)
                precondition(_holds(i))
                let pointer = unsafe _ptr(at: i)
                yield &(unsafe pointer.pointee)
            }
        }

        @inlinable
        public mutating func initialize(at slot: Index<Element>, to element: consuming Element) {
            let handle = insert(element)
            precondition(handle.index == Int(bitPattern: slot))
        }

        @inlinable
        public mutating func move(at slot: Index<Element>) -> Element {
            let i = Int(bitPattern: slot)
            precondition(_holds(i))
            return _vacate(i)
        }
    }
#endif
