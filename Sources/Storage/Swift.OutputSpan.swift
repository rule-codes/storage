#if Memory
    extension Swift::OutputSpan where Element: ~Copyable {

        @unsafe
        @inlinable
        package consuming func _committed(to buffer: UnsafeMutableBufferPointer<Element>) -> Int {
            guard capacity == buffer.count, capacity > 0 else { return 0 }
            return unsafe finalize(for: buffer)
        }
    }
#endif
