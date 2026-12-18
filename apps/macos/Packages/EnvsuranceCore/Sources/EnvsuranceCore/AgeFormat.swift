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

    /// The characters of Bech32, the encoding of age keys, in the order of their values.
    private static let bech32Alphabet = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
    private static let bech32 = Set(bech32Alphabet)
    private static let bech32Values = Dictionary(
        uniqueKeysWithValues: bech32Alphabet.enumerated().map { ($0.element, UInt8($0.offset)) }
    )
    /// The generator of Bech32's checksum (BIP 173).
    private static let bech32Generator: [UInt32] = [0x3B6A_57B2, 0x2650_8E6D, 0x1EA1_19FA, 0x3D42_33DD, 0x2A14_62B3]
    /// Dashes of every kind and invisible marks, which wrapping or copying a key can change, add or drop. The key's
    /// own hyphens come back from its prefix.
    private static let looseMarks: Set<Character> = [
        "-", "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2212}", "\u{00AD}", "\u{200B}",
        "\u{2060}", "\u{FEFF}",
    ]
    /// The most pieces a key is put back together from: a narrow column can break it over many lines.
    private static let maximumPieces = 12

    /// Whether `text` is a post-quantum public key, as far as its shape goes. age checks the rest.
    public static func isRecipient(_ text: String) -> Bool {
        guard text.hasPrefix(recipientPrefix) else {
            return false
        }
        let data = text.dropFirst(recipientPrefix.count)
        return data.count >= 1000 && data.allSatisfy { bech32.contains($0) }
    }

    /// The post-quantum key in what the user pasted, as age writes it, or nil when there is none. The paste can
    /// hold other lines, such as the comments age-keygen writes above the key, and the key itself can come broken
    /// over lines or spaces, as a PDF, an email or a password manager wraps it.
    public static func identity(from pasted: String) -> String? {
        key(withPrefix: identityPrefix, in: pasted)
    }

    /// Whether what the user pasted holds a classic key.
    public static func holdsClassicIdentity(_ pasted: String) -> Bool {
        if key(withPrefix: classicIdentityPrefix, in: pasted) != nil {
            return true
        }
        return pasted.split(whereSeparator: \.isNewline).contains { line in
            line.trimmingCharacters(in: .whitespaces).uppercased().hasPrefix(classicIdentityPrefix)
        }
    }

    /// The first key in `pasted` that starts with `prefix`, as age writes it. Each piece of the paste between
    /// spaces and line breaks that starts like an age key is joined with the pieces after it, one at a time,
    /// until the join is a whole key whose checksum holds. A key with a piece missing or a letter wrong never
    /// passes, since the checksum catches it.
    private static func key(withPrefix prefix: String, in pasted: String) -> String? {
        let bare = prefix.filter { !looseMarks.contains($0) }
        let hrp = String(prefix.dropLast()).lowercased()
        let pieces = pasted.split(whereSeparator: \.isWhitespace).map { piece in
            piece.filter { !looseMarks.contains($0) }.uppercased()
        }
        for start in pieces.indices where pieces[start].hasPrefix("AGE") {
            var joined = ""
            for piece in pieces[start...].prefix(maximumPieces) {
                joined += piece
                guard bare.hasPrefix(joined) || joined.hasPrefix(bare), joined.count <= bare.count + 200 else {
                    break
                }
                guard joined.hasPrefix(bare) else {
                    continue
                }
                let data = String(joined.dropFirst(bare.count)).lowercased()
                if (40...200).contains(data.count), checksumHolds(hrp: hrp, data: data) {
                    return prefix + data.uppercased()
                }
            }
        }
        return nil
    }

    /// Whether `data`, the part of a Bech32 string after its separator, ends in a valid checksum for the part
    /// before it, `hrp`, both in lower case. age writes its keys in Bech32 (BIP 173), without its length limit.
    static func checksumHolds(hrp: String, data: String) -> Bool {
        var values: [UInt8] = []
        values.append(contentsOf: hrp.utf8.map { $0 >> 5 })
        values.append(0)
        values.append(contentsOf: hrp.utf8.map { $0 & 31 })
        for character in data {
            guard let value = bech32Values[character] else {
                return false
            }
            values.append(value)
        }
        var check: UInt32 = 1
        for value in values {
            let top = check >> 25
            check = ((check & 0x1FF_FFFF) << 5) ^ UInt32(value)
            for (index, generator) in bech32Generator.enumerated() where (top >> index) & 1 == 1 {
                check ^= generator
            }
        }
        return check == 1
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
