// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/KeySlot.swift (envsurance)
import CryptoKit
import Foundation

/// The user's key, sealed so that one passkey opens it. Each passkey the user adds gets a slot of its own, a small
/// JSON file in the backup folder, so a passkey can open the backups on any Mac, a new one included. The key itself
/// is never written anywhere else, and the slot holds it sealed with AES-256-GCM under a key derived (HKDF-SHA256)
/// from the secret the passkey gives for the slot's salt, its PRF output. `shared/FORMAT.md` sets out the layout.
/// The text key always opens every snapshot on its own: a slot only spares the user from pasting it.
public struct KeySlot: Codable, Sendable, Hashable, Identifiable {
    /// What every slot file says it is, in its `format` field.
    public static let formatName = "envsurance-key-slot"
    /// The layout this version writes. A slot from a later version is never read or changed.
    public static let currentVersion = 1
    /// The domain every passkey for Envsurance belongs to, its relying party.
    public static let domain = "envsurance.com"
    /// The bytes of a PRF salt.
    public static let saltSize = 32
    /// The bytes of an AES-GCM nonce.
    static let nonceSize = 12
    /// The bytes of the tag at the end of `sealed`.
    static let tagSize = 16
    /// The longest credential id WebAuthn allows.
    static let longestCredentialID = 1023
    /// The longest name a slot keeps.
    static let longestName = 200
    /// The most a sealed key can take: a post-quantum key is about a hundred characters.
    static let largestSealed = 1024
    /// What the derived key is for, before the credential id, in HKDF's info.
    static let derivationLabel = "envsurance key slot v1"

    /// Where the secret that opens a slot is kept.
    public enum Authenticator: String, Codable, Sendable, Hashable {
        /// A passkey kept by iCloud Keychain or another passkey app, which syncs it to the user's devices.
        case passkey
        /// A hardware security key, which keeps its secret on the key.
        case securityKey = "security-key"
    }

    public let format: String
    public let version: Int
    public let relyingParty: String
    /// The passkey's credential id, which the next sign-in asks for.
    public let credentialID: Data
    public let authenticator: Authenticator
    /// The name the passkey was made with, which the user's passkey app shows.
    public let name: String
    /// When the slot was made.
    public let added: Date
    /// The public half of the key the slot holds, `age1pq1…`, so a slot is matched with its key without opening it.
    public let recipient: String
    /// The salt the passkey's PRF output was asked for, which the next sign-in asks for again.
    public let salt: Data
    public let nonce: Data
    /// The key, encrypted, with the 16 bytes of its tag at the end.
    public let sealed: Data

    enum CodingKeys: String, CodingKey {
        case format, version, authenticator, name, added, recipient, salt, nonce, sealed
        case relyingParty = "relying_party"
        case credentialID = "credential_id"
    }

    public var id: Data {
        credentialID
    }

    /// Seals `identity`, the key whose public half is `recipient`, with `secret`, the PRF output a passkey gave for
    /// `salt`. The nonce is new unless a test gives one.
    public static func seal(
        identity: String,
        recipient: String,
        secret: SymmetricKey,
        credentialID: Data,
        salt: Data,
        authenticator: Authenticator,
        name: String,
        added: Date,
        nonce: AES.GCM.Nonce = AES.GCM.Nonce()
    ) throws -> KeySlot {
        guard AgeFormat.identity(from: identity) == identity else {
            throw KeySlotError.notAKey
        }
        let trimmedName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestName))
        let nonceData = nonce.withUnsafeBytes { Data($0) }
        let unsealed = KeySlot(
            version: currentVersion,
            relyingParty: domain,
            credentialID: credentialID,
            authenticator: authenticator,
            name: trimmedName,
            added: added,
            recipient: recipient,
            salt: salt,
            nonce: nonceData,
            sealed: Data()
        )
        try unsealed.checkFields(sealedCount: tagSize + 1)
        let box: AES.GCM.SealedBox
        do {
            box = try AES.GCM.seal(
                Data(identity.utf8),
                using: unsealed.wrappingKey(secret: secret),
                nonce: nonce,
                authenticating: unsealed.associatedData
            )
        } catch {
            throw KeySlotError.notSaved(error.localizedDescription)
        }
        return KeySlot(
            version: currentVersion,
            relyingParty: domain,
            credentialID: credentialID,
            authenticator: authenticator,
            name: trimmedName,
            added: added,
            recipient: recipient,
            salt: salt,
            nonce: nonceData,
            sealed: box.ciphertext + box.tag
        )
    }

    /// The key this slot holds, opened with `secret`, the PRF output the slot's passkey gave for its salt.
    public func open(with secret: SymmetricKey) throws -> String {
        let box: AES.GCM.SealedBox
        do {
            box = try AES.GCM.SealedBox(
                nonce: AES.GCM.Nonce(data: nonce),
                ciphertext: sealed.prefix(sealed.count - KeySlot.tagSize),
                tag: sealed.suffix(KeySlot.tagSize)
            )
        } catch {
            throw KeySlotError.unreadable
        }
        let opened: Data
        do {
            opened = try AES.GCM.open(box, using: wrappingKey(secret: secret), authenticating: associatedData)
        } catch {
            throw KeySlotError.wrongPasskey
        }
        guard let text = String(data: opened, encoding: .utf8), AgeFormat.identity(from: text) == text else {
            throw KeySlotError.notAKey
        }
        return text
    }

    /// The name a new passkey gets: Envsurance, and the start of a fingerprint of the key it seals, so the user's
    /// passkey app tells apart the passkeys of two keys.
    public static func suggestedName(recipient: String) -> String {
        let digest = SHA256.hash(data: Data(recipient.utf8)).prefix(4)
        let hex = digest.map { String(format: "%02X", $0) }.joined()
        return "Envsurance key \(hex.prefix(4)) \(hex.suffix(4))"
    }

    /// The slot in `data`, a slot file's contents. Anything that is not a slot of this version or an earlier one
    /// throws, and a slot from a later version throws `laterVersion`.
    public static func read(_ data: Data) throws -> KeySlot {
        guard data.count <= KeySlotStore.largestFile else {
            throw KeySlotError.unreadable
        }
        do {
            return try decoder.decode(KeySlot.self, from: data)
        } catch let failure as KeySlotError {
            throw failure
        } catch {
            throw KeySlotError.unreadable
        }
    }

    /// The slot as its file holds it: JSON, its keys sorted, so the same slot always gives the same bytes.
    public func encoded() throws -> Data {
        do {
            return try KeySlot.encoder.encode(self)
        } catch {
            throw KeySlotError.notSaved(error.localizedDescription)
        }
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        guard try values.decode(String.self, forKey: .format) == KeySlot.formatName else {
            throw KeySlotError.unreadable
        }
        let version = try values.decode(Int.self, forKey: .version)
        guard version <= KeySlot.currentVersion else {
            throw KeySlotError.laterVersion(version)
        }
        guard version >= 1 else {
            throw KeySlotError.unreadable
        }
        self.init(
            version: version,
            relyingParty: try values.decode(String.self, forKey: .relyingParty),
            credentialID: try values.decode(Data.self, forKey: .credentialID),
            authenticator: try values.decode(Authenticator.self, forKey: .authenticator),
            name: try values.decode(String.self, forKey: .name),
            added: try values.decode(Date.self, forKey: .added),
            recipient: try values.decode(String.self, forKey: .recipient),
            salt: try values.decode(Data.self, forKey: .salt),
            nonce: try values.decode(Data.self, forKey: .nonce),
            sealed: try values.decode(Data.self, forKey: .sealed)
        )
        try checkFields(sealedCount: sealed.count)
    }

    private init(
        version: Int,
        relyingParty: String,
        credentialID: Data,
        authenticator: Authenticator,
        name: String,
        added: Date,
        recipient: String,
        salt: Data,
        nonce: Data,
        sealed: Data
    ) {
        format = KeySlot.formatName
        self.version = version
        self.relyingParty = relyingParty
        self.credentialID = credentialID
        self.authenticator = authenticator
        self.name = name
        self.added = added
        self.recipient = recipient
        self.salt = salt
        self.nonce = nonce
        self.sealed = sealed
    }

    /// Throws `unreadable` unless every field has the size and shape this version gives it.
    private func checkFields(sealedCount: Int) throws {
        guard relyingParty == KeySlot.domain,
              (1...KeySlot.longestCredentialID).contains(credentialID.count),
              !name.isEmpty, name.count <= KeySlot.longestName,
              AgeFormat.isRecipient(recipient),
              salt.count == KeySlot.saltSize,
              nonce.count == KeySlot.nonceSize,
              ((KeySlot.tagSize + 1)...KeySlot.largestSealed).contains(sealedCount)
        else {
            throw KeySlotError.unreadable
        }
    }

    /// The key that seals and opens this slot: HKDF-SHA256 over the passkey's secret, with the slot's salt, and
    /// the derivation label followed by the credential id as its info.
    private func wrappingKey(secret: SymmetricKey) -> SymmetricKey {
        var info = Data(KeySlot.derivationLabel.utf8)
        info.append(credentialID)
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: secret, salt: salt, info: info, outputByteCount: 32)
    }

    /// What the seal also vouches for, so a slot whose fields were changed does not open: its format, version,
    /// domain, credential id, kind, salt and public key, one to a line, the binary ones in base64.
    private var associatedData: Data {
        let lines = [
            format,
            String(version),
            relyingParty,
            credentialID.base64EncodedString(),
            authenticator.rawValue,
            salt.base64EncodedString(),
            recipient,
        ]
        return Data(lines.joined(separator: "\n").utf8)
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        decoder.dataDecodingStrategy = .base64
        return decoder
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        encoder.dataEncodingStrategy = .base64
        return encoder
    }
}
