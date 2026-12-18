// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Gunzip.swift (envsurance)
import Compression
import Foundation

/// Reads gzip (RFC 1952), as `Gzip` writes it and `gzip` makes it: the header, the raw DEFLATE stream, which
/// Apple's Compression framework inflates for its zlib algorithm, and the trailer, whose CRC-32 and length are
/// checked. It reads one member, in memory.
public enum Gunzip {
    /// Why reading failed.
    public enum Failure: Error, Sendable, Hashable {
        /// The data does not start like gzip, or ends too soon.
        case notGzip
        /// The compressed stream could not be inflated.
        case corrupt
        /// What came out does not match the checksum or the length in the trailer.
        case checksumMismatch
        /// What came out would be larger than the limit.
        case tooLarge
    }

    /// The largest archive a snapshot is opened into: far more than any set of key files.
    public static let defaultLimit = 512 * 1_048_576

    /// What the gzip member `data` holds, at most `limit` bytes.
    public static func decompress(_ data: Data, limit: Int = Gunzip.defaultLimit) throws -> Data {
        let bytes = [UInt8](data)
        guard bytes.count >= 18, bytes[0] == 0x1F, bytes[1] == 0x8B, bytes[2] == 0x08 else {
            throw Failure.notGzip
        }
        let flags = bytes[3]
        var offset = 10
        // FEXTRA: a length, then that many bytes.
        if flags & 0x04 != 0 {
            guard offset + 2 <= bytes.count else {
                throw Failure.notGzip
            }
            offset += 2 + (Int(bytes[offset]) | Int(bytes[offset + 1]) << 8)
        }
        // FNAME and FCOMMENT: text ended by a zero byte.
        if flags & 0x08 != 0 {
            offset = try end(ofZeroTerminated: bytes, from: offset)
        }
        if flags & 0x10 != 0 {
            offset = try end(ofZeroTerminated: bytes, from: offset)
        }
        // FHCRC: two bytes of header checksum.
        if flags & 0x02 != 0 {
            offset += 2
        }
        guard offset <= bytes.count - 8 else {
            throw Failure.notGzip
        }
        let expectedChecksum = littleEndian(bytes, at: bytes.count - 8)
        let expectedLength = littleEndian(bytes, at: bytes.count - 4)
        let inflated = try inflate(Data(bytes[offset..<(bytes.count - 8)]), length: Int(expectedLength), limit: limit)
        guard
            CRC32.checksum(inflated) == expectedChecksum,
            UInt32(truncatingIfNeeded: inflated.count) == expectedLength
        else {
            throw Failure.checksumMismatch
        }
        return inflated
    }

    /// Inflates a raw DEFLATE stream that the trailer says comes to `length` bytes. One byte more room than
    /// that tells a stream that would come out longer from one that fits.
    private static func inflate(_ stream: Data, length: Int, limit: Int) throws -> Data {
        guard length <= limit else {
            throw Failure.tooLarge
        }
        guard length > 0 else {
            return Data()
        }
        let capacity = length + 1
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { (target: UnsafeMutableRawBufferPointer) -> Int in
            stream.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Int in
                guard
                    let targetStart = target.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    let sourceStart = source.baseAddress?.assumingMemoryBound(to: UInt8.self)
                else {
                    return 0
                }
                return compression_decode_buffer(
                    targetStart, capacity, sourceStart, stream.count, nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written > 0, written < capacity else {
            throw Failure.corrupt
        }
        output.count = written
        return output
    }

    /// Where the text that starts at `start` ends: just after its zero byte.
    private static func end(ofZeroTerminated bytes: [UInt8], from start: Int) throws -> Int {
        var index = start
        while index < bytes.count, bytes[index] != 0 {
            index += 1
        }
        guard index < bytes.count else {
            throw Failure.notGzip
        }
        return index + 1
    }

    private static func littleEndian(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | UInt32(bytes[offset + 1]) << 8
            | UInt32(bytes[offset + 2]) << 16
            | UInt32(bytes[offset + 3]) << 24
    }
}
