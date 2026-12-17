// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/TarArchive.swift (envsurance)
import Foundation

/// Writes a tar archive in the POSIX format (ustar, with pax headers where ustar has no room), which `tar`
/// on macOS and Linux reads. Every entry is a regular file. It works in memory and writes nothing to disk.
public enum TarArchive {
    private static let block = 512

    /// The archive of `entries`, in their order, ended by two empty blocks.
    public static func make(_ entries: [TarEntry]) -> Data {
        var archive = Data()
        for (index, entry) in entries.enumerated() {
            append(entry, index: index, to: &archive)
        }
        archive.append(Data(count: block * 2))
        return archive
    }

    private static func append(_ entry: TarEntry, index: Int, to archive: inout Data) {
        let mode = entry.mode & 0o777
        let seconds = max(0, Int(entry.modified.timeIntervalSince1970.rounded(.down)))
        let fields: (name: String, prefix: String)
        if let split = ustarFields(for: entry.name) {
            fields = split
        } else {
            // A name that is not plain ASCII or is too long for ustar goes into a pax header, read first.
            let record = paxRecord(key: "path", value: entry.name)
            archive.append(header(name: "PaxHeader/\(index)", prefix: "", size: record.count, mode: 0o644,
                                  seconds: seconds, type: UInt8(ascii: "x")))
            appendPadded(record, to: &archive)
            fields = (fallbackName(for: entry.name), "")
        }
        archive.append(header(name: fields.name, prefix: fields.prefix, size: entry.contents.count, mode: mode,
                              seconds: seconds, type: UInt8(ascii: "0")))
        appendPadded(entry.contents, to: &archive)
    }

    /// The ustar name and prefix fields for a plain ASCII name, or nil when it needs a pax header.
    static func ustarFields(for name: String) -> (name: String, prefix: String)? {
        let bytes = Array(name.utf8)
        guard bytes.allSatisfy({ $0 > 0 && $0 < 0x80 }) else {
            return nil
        }
        if bytes.count <= 100 {
            return (name, "")
        }
        // Split at a slash so the part before it fits in 155 bytes and the part after it in 100.
        for (offset, byte) in bytes.enumerated() where byte == UInt8(ascii: "/") {
            let prefixCount = offset
            let nameCount = bytes.count - offset - 1
            if prefixCount <= 155, nameCount <= 100, nameCount > 0, prefixCount > 0 {
                let prefix = String(decoding: bytes[..<offset], as: UTF8.self)
                let rest = String(decoding: bytes[(offset + 1)...], as: UTF8.self)
                return (rest, prefix)
            }
        }
        return nil
    }

    /// A pax record, `LENGTH key=value\n`, where LENGTH counts the whole record, its own digits included.
    static func paxRecord(key: String, value: String) -> Data {
        let body = " \(key)=\(value)\n"
        let bodyLength = body.utf8.count
        var total = bodyLength + String(bodyLength).count
        while String(total).count + bodyLength != total {
            total = String(total).count + bodyLength
        }
        return Data((String(total) + body).utf8)
    }

    /// What the ustar name field holds after a pax header: the name in ASCII, cut to fit, for a reader that
    /// does not read pax headers.
    private static func fallbackName(for name: String) -> String {
        let ascii = name.unicodeScalars.map { $0.isASCII && $0.value > 0 ? Character($0) : "_" }
        return String(String(ascii).suffix(100))
    }

    private static func appendPadded(_ data: Data, to archive: inout Data) {
        archive.append(data)
        let remainder = data.count % block
        if remainder != 0 {
            archive.append(Data(count: block - remainder))
        }
    }

    private static func header(
        name: String,
        prefix: String,
        size: Int,
        mode: Int,
        seconds: Int,
        type: UInt8
    ) -> Data {
        var bytes = [UInt8](repeating: 0, count: block)
        func put(_ text: String, at offset: Int, length: Int) {
            for (index, byte) in text.utf8.prefix(length).enumerated() {
                bytes[offset + index] = byte
            }
        }
        // A number in octal, padded with zeros, ending in one NUL inside `length`.
        func octal(_ value: Int, at offset: Int, length: Int) {
            let digits = String(value, radix: 8)
            let zeros = String(repeating: "0", count: max(0, length - 1 - digits.count))
            put(zeros + digits, at: offset, length: length - 1)
        }
        put(name, at: 0, length: 100)
        octal(mode, at: 100, length: 8)
        octal(0, at: 108, length: 8)
        octal(0, at: 116, length: 8)
        octal(size, at: 124, length: 12)
        octal(seconds, at: 136, length: 12)
        bytes[156] = type
        put("ustar", at: 257, length: 6)
        put("00", at: 263, length: 2)
        put(prefix, at: 345, length: 155)
        // The checksum adds up every byte of the header, its own field counted as eight spaces.
        for offset in 148..<156 {
            bytes[offset] = UInt8(ascii: " ")
        }
        let sum = bytes.reduce(0) { $0 + Int($1) }
        let digits = String(sum, radix: 8)
        put(String(repeating: "0", count: max(0, 6 - digits.count)) + digits, at: 148, length: 6)
        bytes[154] = 0
        bytes[155] = UInt8(ascii: " ")
        return Data(bytes)
    }
}
