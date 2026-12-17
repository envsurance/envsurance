// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/AgeTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The age helpers that scripts/build-age.sh builds from source: post-quantum keys only, and files that open
/// with the key and nothing else.
@Suite("age")
struct AgeTests {
    private let tool = AgeTool(folder: TestPaths.ageFolder)

    @Test("A new key is post-quantum, and its public half comes back from the key alone")
    func newKey() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let key = try await tool.generateKey()
        #expect(key.identity.hasPrefix(AgeFormat.identityPrefix))
        #expect(AgeFormat.isRecipient(key.recipient))
        #expect(!String(describing: key).contains("AGE-SECRET-KEY"))
        let recipient = try await tool.recipient(forPasted: key.identity)
        #expect(recipient == key.recipient)
        let comments = "# created: 2026-12-17T10:00:00Z\n# public key: \(key.recipient)\n"
        let pasted = comments + "  \(key.identity.lowercased())  \n"
        let fromPaste = try await tool.recipient(forPasted: pasted)
        #expect(fromPaste == key.recipient)
    }

    @Test("A classic key, a broken key and text that is no key are refused")
    func refusals() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let classic = AgeFormat.classicIdentityPrefix + String(repeating: "Q", count: 58)
        await #expect(throws: AgeError.classicKey) {
            try await tool.recipient(forPasted: classic)
        }
        let broken = AgeFormat.identityPrefix + String(repeating: "Q", count: 58)
        await #expect(throws: AgeError.invalidKey) {
            try await tool.recipient(forPasted: broken)
        }
        await #expect(throws: AgeError.invalidKey) {
            try await tool.recipient(forPasted: "hello")
        }
        let classicRecipient = "age1" + String(repeating: "q", count: 58)
        await #expect(throws: AgeError.notPostQuantum) {
            try await tool.encrypt(Data("x".utf8), to: classicRecipient, writingTo: FileHandle.nullDevice)
        }
    }

    @Test("A helper that is missing is named")
    func missingHelper() async throws {
        let empty = try TemporaryFolder()
        defer { empty.remove() }
        await #expect(throws: AgeError.missingTool("age-keygen")) {
            try await AgeTool(folder: empty.url).generateKey()
        }
    }

    @Test("A helper ended by a signal is named with the signal, and never taken for a key that was refused")
    func stoppedHelper() async throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let helper = try base.write(Data("#!/bin/sh\nkill -9 $$\n".utf8), to: "age-keygen")
        let path = helper.path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        let pasted = AgeFormat.identityPrefix + String(repeating: "Q", count: 58)
        await #expect(throws: AgeError.stopped("age-keygen", signal: SIGKILL)) {
            try await AgeTool(folder: base.url).recipient(forPasted: pasted)
        }
    }

    @Test("What age encrypts carries one post-quantum stanza and opens with the key")
    func roundTrip() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let base = try TemporaryFolder()
        defer { base.remove() }
        let key = try await tool.generateKey()
        let identityFile = try base.write(Data((key.identity + "\n").utf8), to: "key.txt")
        // More than a pipe holds, so the helper reads while the app still writes.
        let plaintext = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
        let encrypted = try base.write(Data(), to: "snapshot.age")
        let handle = try FileHandle(forWritingTo: encrypted)
        try await tool.encrypt(plaintext, to: key.recipient, writingTo: handle)
        try handle.close()
        let start = try Data(contentsOf: encrypted).prefix(16_384)
        #expect(AgeFormat.stanzaTypes(in: Data(start)) == [AgeFormat.postQuantumStanza])
        let opened = base.url.appending(path: "opened", directoryHint: .notDirectory)
        try await tool.decrypt(encrypted, identityFile: identityFile, into: opened)
        #expect(try Data(contentsOf: opened) == plaintext)
    }

    @Test("The header reader finds each stanza and refuses what is not a whole age header")
    func headerReader() {
        let header = "age-encryption.org/v1\n-> mlkem768x25519 abc\nYmFzZTY0\n-> X25519 def\nYmFzZQ\n--- bWFj\n"
        var data = Data(header.utf8)
        data.append(contentsOf: [0xFF, 0x00, 0x13])
        #expect(AgeFormat.stanzaTypes(in: data) == ["mlkem768x25519", "X25519"])
        #expect(AgeFormat.stanzaTypes(in: Data("age-encryption.org/v1\n-> x25519 a\n".utf8)) == nil)
        #expect(AgeFormat.stanzaTypes(in: Data("hello\n--- bWFj\n".utf8)) == nil)
        #expect(AgeFormat.isRecipient("age1pq1" + String(repeating: "q", count: 1950)))
        #expect(!AgeFormat.isRecipient("age1" + String(repeating: "q", count: 1950)))
        #expect(!AgeFormat.isRecipient("age1pq1" + String(repeating: "b", count: 1950)))
        let classic = AgeFormat.classicIdentityPrefix + String(repeating: "Q", count: 58)
        #expect(AgeFormat.identity(from: classic) == nil)
        #expect(AgeFormat.holdsClassicIdentity("note\n" + classic))
        let modern = AgeFormat.identityPrefix + String(repeating: "Q", count: 58)
        #expect(AgeFormat.identity(from: "  " + modern.lowercased() + "\n") == modern)
    }
}
