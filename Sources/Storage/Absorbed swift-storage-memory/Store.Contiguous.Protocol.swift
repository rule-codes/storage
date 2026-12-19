public import Index
public import Span
public import Store

public protocol __StoreContiguousProtocol: Store.`Protocol`, ~Copyable {

    @_lifetime(borrow self)
    func span(count: Index<Element>.Count) -> Swift::Span<Element>

    @_lifetime(&self)
    mutating func mutableSpan(count: Index<Element>.Count) -> Span<Element>.Mutable
}

extension Store.Contiguous {

    public typealias `Protocol` = __StoreContiguousProtocol
}
