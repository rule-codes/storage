public import Index_Test_Support
public import Storage
public import Store_Test_Support

extension Store.Contiguous {
    public enum Laws {}
}

extension Store.Contiguous.Laws {
    public static func views<S: Store.Contiguous.`Protocol` & ~Copyable>(
        _ store: inout S,
        count: Index<S.Element>.Count
    ) -> Bool where S.Element: Copyable & Equatable {
        var elements: [S.Element] = []
        do {
            let read = store.span(count: count)
            for place in read.indices { elements.append(read[place]) }
        }
        let reversed = Array(elements.reversed())
        do {
            var write = store.mutableSpan(count: count)
            guard write.count == elements.count else { return false }
            for place in write.indices {
                guard write[place] == elements[place] else { return false }
                write[place] = reversed[place]
            }
        }
        var found: [S.Element] = []
        do {
            let read = store.span(count: count)
            for place in read.indices { found.append(read[place]) }
        }
        var write = store.mutableSpan(count: count)
        for place in write.indices { write[place] = elements[place] }
        return found == reversed
    }
}
