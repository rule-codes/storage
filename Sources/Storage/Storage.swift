public struct Storage<Allocation: ~Copyable>: ~Copyable {}

extension Storage: Swift.Sendable where Allocation: Swift.Sendable {}
extension Storage: Swift.Equatable where Allocation: Swift.Equatable {}
extension Storage: Swift.Hashable where Allocation: Swift.Hashable {}
