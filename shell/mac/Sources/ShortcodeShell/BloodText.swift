// How text crosses to Blood: as UTF-8 bytes and their number, never ended
// with a NUL.

extension String {
    package init(_ bytes: UnsafePointer<UInt8>?, _ length: Int) {
        self.init(decoding: UnsafeBufferPointer(start: bytes, count: length), as: UTF8.self)
    }

    /// The number of bytes written, or -1 when they do not fit.
    package func copy(to buffer: UnsafeMutablePointer<UInt8>, _ size: Int) -> Int32 {
        guard utf8.count <= size else { return -1 }
        return Int32(UnsafeMutableBufferPointer(start: buffer, count: size).update(fromContentsOf: utf8))
    }
}
