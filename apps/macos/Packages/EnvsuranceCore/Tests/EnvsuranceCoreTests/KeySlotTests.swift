// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/KeySlotTests.swift (envsurance)
import CryptoKit
import Foundation
import Testing
@testable import EnvsuranceCore

@Suite("Passkey slots")
struct KeySlotTests {
    /// A key with a checksum that holds, made by the tests.
    static let identity = TestKeys.identity(payload: Array(1...32))
    /// A public key of a post-quantum key's shape.
    static let recipient = "age1pq1" + String(repeating: "q", count: 1950)
    /// The secret a passkey's PRF would give: 32 bytes, 0 to 31. Computed, so no key is shared state.
    static var secret: SymmetricKey {
        SymmetricKey(data: Data((0...31).map { UInt8($0) }))
    }
    static let salt = Data((32...63).map { UInt8($0) })
    static let credentialID = Data((1...16).map { UInt8($0) })
    /// Whole seconds, the precision a slot's file keeps.
    static let added = Date(timeIntervalSince1970: 1_797_000_000)

    static func slot(nonce: AES.GCM.Nonce = AES.GCM.Nonce()) throws -> KeySlot {
        try KeySlot.seal(
            identity: identity,
            recipient: recipient,
            secret: secret,
            credentialID: credentialID,
            salt: salt,
            authenticator: .passkey,
            name: KeySlot.suggestedName(recipient: recipient),
            added: added,
            nonce: nonce
        )
    }

    /// The slot's file with the field `key` set to `value`.
    static func changed(_ slot: KeySlot, _ key: String, to value: Any) throws -> Data {
        let parsed = try JSONSerialization.jsonObject(with: slot.encoded())
        var object = try #require(parsed as? [String: Any])
        object[key] = value
        return try JSONSerialization.data(withJSONObject: object)
    }

    @Test("A slot sealed with a passkey's secret gives the key back with that secret")
    func sealsAndOpens() throws {
        let slot = try Self.slot()
        let opened = try slot.open(with: Self.secret)
        #expect(opened == Self.identity)
        #expect(slot.recipient == Self.recipient)
        #expect(slot.sealed.count == Self.identity.utf8.count + 16)
    }

    @Test("A fixed nonce gives the bytes FORMAT.md's construction gives, computed apart in Python")
    func fixedVector() throws {
        let nonce = try AES.GCM.Nonce(data: Data((64...75).map { UInt8($0) }))
        let slot = try Self.slot(nonce: nonce)
        let expected = """
            Yp116d2kkQi6JRRsquPGyhVXKiXb3IxuDt5pjU/3yHlVwayf0m2euswPBSiieL6+Ym1NVps4YsediOQwvpRevK8uyjqNgQW0ZbJ1O1NEOfD\
            t8gJMkBlJ8PldtVV2
            """
        #expect(slot.sealed.base64EncodedString() == expected)
        #expect(KeySlotStore.fileName(for: Self.credentialID) == "passkey-5dfbabeedf318bf3.json")
        #expect(KeySlot.suggestedName(recipient: Self.recipient) == "Envsurance key D0F6 9427")
    }

    @Test("Another passkey's secret does not open a slot")
    func otherSecretRefused() throws {
        let slot = try Self.slot()
        let other = SymmetricKey(data: Data(repeating: 9, count: 32))
        #expect(throws: KeySlotError.wrongPasskey) {
            try slot.open(with: other)
        }
    }

    @Test("A slot whose public key, kind or salt was changed in its file does not open")
    func changedFieldsRefused() throws {
        let slot = try Self.slot()
        let changes: [(String, Any)] = [
            ("recipient", "age1pq1" + String(repeating: "q", count: 1949) + "p"),
            ("authenticator", "security-key"),
            ("salt", Data(repeating: 7, count: 32).base64EncodedString()),
        ]
        for (key, value) in changes {
            let read = try KeySlot.read(Self.changed(slot, key, to: value))
            #expect(throws: KeySlotError.wrongPasskey) {
                try read.open(with: Self.secret)
            }
        }
    }

    @Test("A slot from a later version is refused by its version; anything that is not a slot is unreadable")
    func refusals() throws {
        let slot = try Self.slot()
        let later = KeySlot.currentVersion + 1
        #expect(throws: KeySlotError.laterVersion(later)) {
            try KeySlot.read(Self.changed(slot, "version", to: later))
        }
        let unreadable: [(String, Any)] = [
            ("format", "something-else"),
            ("version", 0),
            ("relying_party", "example.com"),
            ("salt", Data(repeating: 7, count: 31).base64EncodedString()),
            ("nonce", Data(repeating: 7, count: 16).base64EncodedString()),
            ("recipient", "age1pq1short"),
            ("name", ""),
        ]
        for (key, value) in unreadable {
            #expect(throws: KeySlotError.unreadable) {
                try KeySlot.read(Self.changed(slot, key, to: value))
            }
        }
        #expect(throws: KeySlotError.unreadable) {
            try KeySlot.read(Data("{ not json".utf8))
        }
        #expect(throws: KeySlotError.unreadable) {
            try KeySlot.read(Data(repeating: 32, count: KeySlotStore.largestFile + 1))
        }
    }

    @Test("Only a post-quantum key is sealed")
    func sealsKeysOnly() {
        #expect(throws: KeySlotError.notAKey) {
            try KeySlot.seal(
                identity: "AGE-SECRET-KEY-1QQQQ",
                recipient: Self.recipient,
                secret: Self.secret,
                credentialID: Self.credentialID,
                salt: Self.salt,
                authenticator: .passkey,
                name: "Envsurance key",
                added: Self.added
            )
        }
    }

    @Test("The store writes each slot to its own file, readable by the user alone, lists it, and removes it")
    func storeRoundTrip() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let slot = try Self.slot()
        let file = try KeySlotStore.save(slot, in: folder.url)
        #expect(file.lastPathComponent == "passkey-5dfbabeedf318bf3.json")
        #expect(file.deletingLastPathComponent().lastPathComponent == KeySlotStore.folderName)
        #expect(file.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent == "Envsurance")
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
        let permissions = (attributes[.posixPermissions] as? NSNumber)?.intValue
        #expect(permissions == 0o600)
        let listing = KeySlotStore.list(in: folder.url)
        #expect(listing.slots == [slot])
        #expect(listing.unreadable == 0)
        // Saving the same slot again replaces its file.
        try KeySlotStore.save(slot, in: folder.url)
        #expect(KeySlotStore.list(in: folder.url).slots.count == 1)
        try KeySlotStore.remove(slot, in: folder.url)
        #expect(KeySlotStore.list(in: folder.url).slots.isEmpty)
        // A slot that is gone already counts as removed.
        try KeySlotStore.remove(slot, in: folder.url)
    }

    @Test("A listing tells the slots of one key from the slots of every other, such as one that was reset")
    func slotsByKey() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let earlier = "age1pq1" + String(repeating: "p", count: 1950)
        /// A slot of `recipient`'s key, sealed by the passkey `credential`.
        func slot(of recipient: String, credential: UInt8) throws -> KeySlot {
            try KeySlot.seal(
                identity: Self.identity,
                recipient: recipient,
                secret: Self.secret,
                credentialID: Data([credential]),
                salt: Self.salt,
                authenticator: .passkey,
                name: KeySlot.suggestedName(recipient: recipient),
                added: Self.added
            )
        }
        let before = try slot(of: earlier, credential: 1)
        let now = try slot(of: Self.recipient, credential: 2)
        for one in [before, now] {
            try KeySlotStore.save(one, in: folder.url)
        }
        let listing = KeySlotStore.list(in: folder.url)
        #expect(listing.slots.count == 2)
        #expect(listing.slots(of: Self.recipient) == [now])
        #expect(listing.others(than: Self.recipient) == [before])
        #expect(listing.slots(of: earlier) == [before])
        #expect(KeySlotStore.Listing.empty.others(than: earlier).isEmpty)
    }

    @Test("Listing passes over other and hidden files, counts the ones it can't read, and finds no folder empty")
    func listingSkips() throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        #expect(KeySlotStore.list(in: folder.url) == .empty)
        let slot = try Self.slot()
        try KeySlotStore.save(slot, in: folder.url)
        try folder.write([
            "Envsurance/Passkeys/notes.txt": "not a slot",
            "Envsurance/Passkeys/.passkey-hidden.json": "{}",
            "Envsurance/Passkeys/passkey-broken.json": "{ not json",
        ])
        try folder.write(
            Self.changed(slot, "version", to: KeySlot.currentVersion + 1),
            to: "Envsurance/Passkeys/passkey-later.json"
        )
        let listing = KeySlotStore.list(in: folder.url)
        #expect(listing.slots == [slot])
        #expect(listing.unreadable == 1)
        #expect(listing.laterVersion == 1)
    }
}
