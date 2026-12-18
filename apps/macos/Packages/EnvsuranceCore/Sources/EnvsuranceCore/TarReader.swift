// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/TarReader.swift (envsurance)
import Foundation

/// Reads a tar archive in the POSIX format, as `TarArchive` writes it and `tar` on macOS and Linux makes it:
/// regular files, named by their ustar fields, a pax header or a GNU long name. Folders are passed over. A link
/// or a device is refused, since a snapshot holds files only, and so is a name that is absolute or climbs out
/// with `..`, since restoring it would write outside the place it is restored to.
public enum TarReader {
    /// Why an archive was refused.
    public enum Failure: Error, Sendable, Hashable {
        /// The archive ends inside a header or a file.
        case truncated
        /// A header's checksum or numbers do not add up.
        case badHeader
        /// An entry that is neither a file nor a folder, such as a link. Holds its name.
        case notAFile(String)
        /// A name that is absolute or climbs out with `..`. Holds it.
        case unsafeName(String)
    }

    private static let block = 512

    /// The files in `archive`, in its order, each with a clean relative name.
    public static func entries(in archive: Data) throws -> [TarEntry] {
        let bytes = [UInt8](archive)
        var entries: [TarEntry] = []
        var offset = 0
        // A name a pax header or a GNU long name gave the entry that follows it.
        var nextName: String?
        while offset + block <= bytes.count {
            let header = Array(bytes[offset..<(offset + block)])
            if header.allSatisfy({ $0 == 0 }) {
                break
            }
            guard checksumMatches(header) else {
                throw Failure.badHeader
            }
            guard
                let size = number(in: header, at: 124, length: 12),
                let mode = number(in: header, at: 100, length: 8),
                let seconds = number(in: header, at: 136, length: 12)
            else {
                throw Failure.badHeader
            }
            let start = offset + block
            guard size >= 0, start + size <= bytes.count else {
                throw Failure.truncated
            }
            let contents = Data(bytes[start..<(start + size)])
            offset = start + (size + block - 1) / block * block
            let type = header[156]
            switch type {
            case UInt8(ascii: "x"):
                nextName = paxPath(in: contents) ?? nextName
            case UInt8(ascii: "g"):
                // Settings for the whole archive, such as a comment: nothing a file needs.
                break
            case UInt8(ascii: "L"):
                nextName = String(decoding: contents.prefix { $0 != 0 }, as: UTF8.self)
            case UInt8(ascii: "5"):
                nextName = nil
            case UInt8(ascii: "0"), 0:
                let name = try safeName(nextName ?? ustarName(header))
                nextName = nil
                let modified = Date(timeIntervalSince1970: TimeInterval(seconds))
                entries.append(TarEntry(name: name, mode: mode & 0o777, modified: modified, contents: contents))
            default:
                throw Failure.notAFile(nextName ?? ustarName(header))
            }
        }
        return entries
    }

    /// `name` with empty and `.` parts dropped, or a refusal when it is absolute or holds `..`.
    static func safeName(_ name: String) throws -> String {
        let parts = name.split(separator: "/", omittingEmptySubsequences: true).filter { $0 != "." }
        guard !name.hasPrefix("/"), !parts.isEmpty, !parts.contains("..") else {
            throw Failure.unsafeName(name)
        }
        return parts.joined(separator: "/")
    }

    /// The name from the ustar fields: the prefix, a slash and the name, when the prefix is there.
    private static func ustarName(_ header: [UInt8]) -> String {
        let name = text(in: header, at: 0, length: 100)
        let isUstar = text(in: header, at: 257, length: 5) == "ustar"
        let prefix = isUstar ? text(in: header, at: 345, length: 155) : ""
        return prefix.isEmpty ? name : prefix + "/" + name
    }

    /// The `path` record of a pax header, `LENGTH path=value\n`, if it has one. LENGTH counts the whole
    /// record, its own digits included.
    private static func paxPath(in records: Data) -> String? {
        let bytes = [UInt8](records)
        var offset = 0
        var found: String?
        while offset < bytes.count {
            guard
                let space = bytes[offset...].firstIndex(of: UInt8(ascii: " ")),
                let length = Int(String(decoding: bytes[offset..<space], as: UTF8.self)),
                length > 0,
                space + 1 < offset + length,
                offset + length <= bytes.count
            else {
                break
            }
            // `key=value` and its newline.
            let body = bytes[(space + 1)..<(offset + length)]
            if
                body.last == UInt8(ascii: "\n"),
                let equals = body.firstIndex(of: UInt8(ascii: "=")),
                String(decoding: body[body.startIndex..<equals], as: UTF8.self) == "path"
            {
                found = String(decoding: body[(equals + 1)..<(body.endIndex - 1)], as: UTF8.self)
            }
            offset += length
        }
        return found
    }

    /// A number field: octal digits, or base 256 when its first byte has the high bit set.
    private static func number(in header: [UInt8], at offset: Int, length: Int) -> Int? {
        let field = header[offset..<(offset + length)]
        if let first = field.first, first & 0x80 != 0 {
            var value = Int(first & 0x7F)
            for byte in field.dropFirst() {
                guard value <= (Int.max >> 8) else {
                    return nil
                }
                value = value << 8 | Int(byte)
            }
            return value
        }
        let digits = field.drop { $0 == UInt8(ascii: " ") || $0 == 0 }.prefix { $0 != UInt8(ascii: " ") && $0 != 0 }
        guard !digits.isEmpty else {
            return 0
        }
        return Int(String(decoding: digits, as: UTF8.self), radix: 8)
    }

    /// Text up to its first zero byte, within the field.
    private static func text(in header: [UInt8], at offset: Int, length: Int) -> String {
        String(decoding: header[offset..<(offset + length)].prefix { $0 != 0 }, as: UTF8.self)
    }

    /// Whether the checksum field matches the header's bytes, the field itself counted as eight spaces.
    private static func checksumMatches(_ header: [UInt8]) -> Bool {
        guard let stored = number(in: header, at: 148, length: 8) else {
            return false
        }
        var sum = 0
        for (index, byte) in header.enumerated() {
            sum += (148..<156).contains(index) ? Int(UInt8(ascii: " ")) : Int(byte)
        }
        return sum == stored
    }
}
