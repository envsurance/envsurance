// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/AgeFormat.swift (envsurance)
import Foundation

/// What age's post-quantum keys and files look like. The app uses these only: no classic key reaches age,
/// and every snapshot's header is read back before it is kept.
public enum AgeFormat {
    /// The start of a post-quantum public key.
    public static let recipientPrefix = "age1pq1"
    /// The start of a post-quantum key, the one the user keeps.
    public static let identityPrefix = "AGE-SECRET-KEY-PQ-1"
    /// The start of a classic key, which the app refuses.
    public static let classicIdentityPrefix = "AGE-SECRET-KEY-1"
    /// The stanza an age file holds for a post-quantum key: ML-KEM-768 with X25519.
    public static let postQuantumStanza = "mlkem768x25519"
    /// The first line of every age file.
    public static let headerLine = "age-encryption.org/v1"

    /// The characters of Bech32, the encoding of age keys.
    private static let bech32 = Set("qpzry9x8gf2tvdw0s3jn54khce6mua7l")

    /// Whether `text` is a post-quantum public key, as far as its shape goes. age checks the rest.
    public static func isRecipient(_ text: String) -> Bool {
        guard text.hasPrefix(recipientPrefix) else {
            return false
        }
        let data = text.dropFirst(recipientPrefix.count)
        return data.count >= 1000 && data.allSatisfy { bech32.contains($0) }
    }

    /// The post-quantum key in what the user pasted, as age writes it, or nil when there is none. The paste can
    /// hold other lines, such as the comments age-keygen writes above the key.
    public static func identity(from pasted: String) -> String? {
        for line in pasted.split(whereSeparator: \.isNewline) {
            let candidate = line.trimmingCharacters(in: .whitespaces).uppercased()
            guard candidate.hasPrefix(identityPrefix) else {
                continue
            }
            let data = candidate.dropFirst(identityPrefix.count).lowercased()
            guard (40...200).contains(data.count), data.allSatisfy({ bech32.contains($0) }) else {
                return nil
            }
            return candidate
        }
        return nil
    }

    /// Whether what the user pasted holds a classic key.
    public static func holdsClassicIdentity(_ pasted: String) -> Bool {
        pasted.split(whereSeparator: \.isNewline).contains { line in
            line.trimmingCharacters(in: .whitespaces).uppercased().hasPrefix(classicIdentityPrefix)
        }
    }

    /// The type of each recipient stanza in the header at the start of an age file, or nil when `start` does
    /// not begin with a whole age header. The header is text and ends with the line that starts with `---`.
    public static func stanzaTypes(in start: Data) -> [String]? {
        var lines: [String] = []
        var lineStart = start.startIndex
        var ended = false
        for index in start.indices where start[index] == 0x0A {
            guard let line = String(data: start[lineStart..<index], encoding: .utf8) else {
                return nil
            }
            lines.append(line)
            lineStart = start.index(after: index)
            if line.hasPrefix("---") {
                ended = true
                break
            }
        }
        guard ended, lines.first == headerLine, lines.last?.hasPrefix("--- ") == true else {
            return nil
        }
        return lines.dropFirst().filter { $0.hasPrefix("-> ") }.map { line in
            String(line.dropFirst(3).split(separator: " ").first ?? "")
        }
    }
}
