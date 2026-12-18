// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/TestKeys.swift (envsurance)
@testable import EnvsuranceCore

/// Keys in age's form with a checksum that holds, made by the tests so that no key is kept in the repo. The
/// encoder is written apart from AgeFormat's checksum, so each checks the other.
enum TestKeys {
    /// A post-quantum key around `payload`, as age writes it: 32 bytes make a key of age's own length.
    static func identity(payload: [UInt8]) -> String {
        made(prefix: AgeFormat.identityPrefix, payload: payload)
    }

    /// A key that starts with `prefix`, its Bech32 separator included, around `payload`, with a Bech32 checksum
    /// (BIP 173) over the prefix in lower case.
    static func made(prefix: String, payload: [UInt8]) -> String {
        let alphabet = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
        let hrp = Array(prefix.dropLast().lowercased().utf8)
        var groups: [UInt32] = []
        var accumulator: UInt32 = 0
        var bits = 0
        for byte in payload {
            accumulator = (accumulator << 8) | UInt32(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                groups.append((accumulator >> UInt32(bits)) & 31)
            }
        }
        if bits > 0 {
            groups.append((accumulator << UInt32(5 - bits)) & 31)
        }
        var values = hrp.map { UInt32($0 >> 5) }
        values.append(0)
        values += hrp.map { UInt32($0 & 31) }
        values += groups
        values += [0, 0, 0, 0, 0, 0]
        let generators: [UInt32] = [0x3B6A_57B2, 0x2650_8E6D, 0x1EA1_19FA, 0x3D42_33DD, 0x2A14_62B3]
        var check: UInt32 = 1
        for value in values {
            let top = check >> 25
            check = ((check & 0x1FF_FFFF) << 5) ^ value
            for (index, generator) in generators.enumerated() where (top >> UInt32(index)) & 1 == 1 {
                check ^= generator
            }
        }
        check ^= 1
        let checksum = (0..<6).map { (check >> UInt32(5 * (5 - $0))) & 31 }
        let letters = (groups + checksum).map { alphabet[Int($0)] }
        return prefix + String(letters).uppercased()
    }
}
