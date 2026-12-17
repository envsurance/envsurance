// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Gzip.swift (envsurance)
import Compression
import Foundation

/// Writes gzip (RFC 1952), which `tar -xzf` reads: the deflate stream comes from Apple's Compression
/// framework, which writes raw DEFLATE (RFC 1951) for its zlib algorithm, and the header and the trailer are
/// written here. It works in memory.
public enum Gzip {
    /// Why compressing failed.
    public enum Failure: Error, Sendable, Hashable {
        /// The Compression framework wrote nothing.
        case compressionFailed
    }

    /// `data`, compressed into one gzip member.
    public static func compress(_ data: Data) throws -> Data {
        // The header: the magic number, deflate, no flags, no time, no extra flags, and Unix as the system.
        var output = Data([0x1F, 0x8B, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03])
        output.append(try deflate(data))
        appendLittleEndian(CRC32.checksum(data), to: &output)
        appendLittleEndian(UInt32(truncatingIfNeeded: data.count), to: &output)
        return output
    }

    private static func deflate(_ data: Data) throws -> Data {
        guard !data.isEmpty else {
            // An empty stream: one final block, fixed codes, holding only its end.
            return Data([0x03, 0x00])
        }
        // Deflate grows data that does not compress by a few bytes per 64 KB block at most.
        let capacity = data.count + data.count / 8 + 1024
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { (target: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (source: UnsafeRawBufferPointer) -> Int in
                guard
                    let targetStart = target.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    let sourceStart = source.baseAddress?.assumingMemoryBound(to: UInt8.self)
                else {
                    return 0
                }
                return compression_encode_buffer(targetStart, capacity, sourceStart, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else {
            throw Failure.compressionFailed
        }
        output.count = written
        return output
    }

    private static func appendLittleEndian(_ value: UInt32, to data: inout Data) {
        data.append(contentsOf: [
            UInt8(truncatingIfNeeded: value),
            UInt8(truncatingIfNeeded: value >> 8),
            UInt8(truncatingIfNeeded: value >> 16),
            UInt8(truncatingIfNeeded: value >> 24),
        ])
    }
}
