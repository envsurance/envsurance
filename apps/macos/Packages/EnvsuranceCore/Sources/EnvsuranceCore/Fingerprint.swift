// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Fingerprint.swift (envsurance)
import CryptoKit
import Foundation

/// What decides whether anything changed since the last snapshot: a SHA-256 over each file's name, its
/// permissions and the SHA-256 of its contents. A file that was only touched, or saved unchanged, changes
/// nothing. The fingerprint is kept in the settings and says nothing about any file's contents.
public enum Fingerprint {
    /// The fingerprint of these entries, in any order, as 64 hex digits.
    public static func of(_ entries: [TarEntry]) -> String {
        var hasher = SHA256()
        for entry in entries.sorted(by: { $0.name < $1.name }) {
            hasher.update(data: Data(entry.name.utf8))
            hasher.update(data: Data([0]))
            hasher.update(data: Data(String(entry.mode & 0o777, radix: 8).utf8))
            hasher.update(data: Data([0]))
            hasher.update(data: Data(SHA256.hash(data: entry.contents)))
            hasher.update(data: Data([0x0A]))
        }
        return hex(Data(hasher.finalize()))
    }

    static func hex(_ data: Data) -> String {
        data.map { byte in
            let digits = String(byte, radix: 16)
            return digits.count == 1 ? "0" + digits : digits
        }.joined()
    }
}
