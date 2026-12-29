// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/BackupRunnerTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// A backup from end to end, opened the way shared/FORMAT.md tells a user to: age, then tar.
@Suite("Backups")
struct BackupRunnerTests {
    private let tool = AgeTool(folder: TestPaths.ageFolder)
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    /// A home folder with two projects' worth of files, a key, and where snapshots go.
    private struct Setup {
        let base: TemporaryFolder
        let folderID: UUID
        let home: URL
        let developer: URL
        let snapshots: URL
        let key: AgeKey

        func request(
            date: Date,
            previous: String? = nil,
            leftOut: [LeftOut] = [],
            presets: [String] = ["env", "keys"]
        ) -> BackupRequest {
            BackupRequest(
                roots: [WatchedRoot(id: folderID, url: developer)],
                selection: Selection(presetIDs: presets),
                leftOut: leftOut,
                home: home,
                snapshotFolder: snapshots,
                recipient: key.recipient,
                previousFingerprint: previous,
                date: date
            )
        }

        func snapshotNames() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: snapshots.path(percentEncoded: false)).sorted()
        }
    }

    private func setUp() async throws -> Setup {
        let base = try TemporaryFolder()
        try base.write([
            "home/Developer/app/.env": "A=1\n",
            "home/Developer/app/.env.example": "A=\n",
            "home/Developer/app/certs/server.pem": "PEM\n",
            "home/Developer/app/node_modules/pkg/.env": "X=1\n",
            "home/Developer/other/.env": "B=2\n",
        ])
        try base.folder("home/Developer/app/.git")
        try base.write(Data(repeating: 0x41, count: Presets.maxFileBytes + 1), to: "home/Developer/app/big.env")
        let key = try await tool.generateKey()
        let home = base.url.appending(path: "home", directoryHint: .isDirectory)
        return Setup(
            base: base,
            folderID: UUID(),
            home: home,
            developer: home.appending(path: "Developer", directoryHint: .isDirectory),
            snapshots: base.url.appending(path: "Drive/Envsurance/Test Mac", directoryHint: .isDirectory),
            key: key
        )
    }

    private func saved(_ outcome: BackupOutcome) -> (record: BackupRecord, notes: BackupNotes)? {
        guard case .saved(let record, let notes) = outcome else {
            return nil
        }
        return (record, notes)
    }

    @Test("A snapshot holds the selected files under their paths from home, and opens with age and tar")
    func snapshotOpens() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let setup = try await setUp()
        defer { setup.base.remove() }
        let outcome = try await BackupRunner(age: tool).run(setup.request(date: date))
        let result = try #require(saved(outcome))
        #expect(result.record.fileName == SnapshotName.make(for: date))
        #expect(result.record.files == 3)
        #expect(result.record.projects == 1)
        #expect(result.notes.tooLarge == 1)
        #expect(try setup.snapshotNames() == [result.record.fileName])

        let snapshot = setup.snapshots.appending(path: result.record.fileName, directoryHint: .notDirectory)
        let start = try Data(contentsOf: snapshot).prefix(16_384)
        #expect(AgeFormat.stanzaTypes(in: Data(start)) == [AgeFormat.postQuantumStanza])

        let identity = try setup.base.write(Data((setup.key.identity + "\n").utf8), to: "key.txt")
        let opened = setup.base.url.appending(path: "opened.tar.gz", directoryHint: .notDirectory)
        try await tool.decrypt(snapshot, identityFile: identity, into: opened)
        let out = try setup.base.folder("Restored")
        let extract = try await Shell.run(
            "/usr/bin/tar",
            ["-xzf", opened.path(percentEncoded: false), "-C", out.path(percentEncoded: false)]
        )
        #expect(extract.status == 0, "\(extract.errors)")
        let restored = [
            "Developer/app/.env": "A=1\n",
            "Developer/other/.env": "B=2\n",
            "Developer/app/certs/server.pem": "PEM\n",
        ]
        for (path, text) in restored {
            let file = out.appending(path: path, directoryHint: .notDirectory)
            #expect(try String(contentsOf: file, encoding: .utf8) == text, "\(path)")
        }
        let listing = try await Shell.run("/usr/bin/tar", ["-tzf", opened.path(percentEncoded: false)])
        #expect(Set(listing.text.split(separator: "\n").map(String.init)) == Set(restored.keys))
    }

    @Test("Unchanged files write nothing, a touched file changes nothing, and a changed one makes a snapshot")
    func onlyChangesMakeSnapshots() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let setup = try await setUp()
        defer { setup.base.remove() }
        let runner = BackupRunner(age: tool)
        let firstOutcome = try await runner.run(setup.request(date: date))
        let first = try #require(saved(firstOutcome))

        let second = try await runner.run(setup.request(date: date + 1, previous: first.record.fingerprint))
        #expect(second == .unchanged(files: 3, projects: 1, notes: first.notes))

        let env = setup.developer.appending(path: "app/.env", directoryHint: .notDirectory)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_900_000_000)],
            ofItemAtPath: env.path(percentEncoded: false)
        )
        let third = try await runner.run(setup.request(date: date + 2, previous: first.record.fingerprint))
        #expect(third == .unchanged(files: 3, projects: 1, notes: first.notes))

        try Data("A=2\n".utf8).write(to: env)
        let fourthOutcome = try await runner.run(setup.request(date: date + 3, previous: first.record.fingerprint))
        let fourth = try #require(saved(fourthOutcome))
        #expect(fourth.record.fingerprint != first.record.fingerprint)
        #expect(try setup.snapshotNames().count == 2)
    }

    @Test("After a reset, unchanged files make a snapshot only the new key opens, and the old key opens the old one")
    func newKey() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let setup = try await setUp()
        defer { setup.base.remove() }
        let runner = BackupRunner(age: tool)
        let before = try await runner.run(setup.request(date: date))
        let old = try #require(saved(before)).record
        let key = try await tool.generateKey()
        var request = setup.request(date: date + 1)
        request.recipient = key.recipient
        let after = try await runner.run(request)
        let new = try #require(saved(after)).record
        #expect(new.fingerprint == old.fingerprint)

        let opener = SnapshotOpener(age: tool)
        let files = [old, new].map { setup.snapshots.appending(path: $0.fileName, directoryHint: .notDirectory) }
        let fromOld = try await opener.entries(of: files[0], identity: setup.key.identity)
        let fromNew = try await opener.entries(of: files[1], identity: key.identity)
        #expect(fromOld == fromNew)
        await #expect(throws: AgeError.wrongKey) {
            try await opener.entries(of: files[0], identity: key.identity)
        }
        await #expect(throws: AgeError.wrongKey) {
            try await opener.entries(of: files[1], identity: setup.key.identity)
        }
    }

    @Test("What the user left out stays out")
    func leftOutStaysOut() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let setup = try await setUp()
        defer { setup.base.remove() }
        let leftOut = [LeftOut(folderID: setup.folderID, path: ["other"])]
        let outcome = try await BackupRunner(age: tool).run(setup.request(date: date, leftOut: leftOut))
        let result = try #require(saved(outcome))
        #expect(result.record.files == 2)
        #expect(result.record.projects == 1)
    }

    @Test("A backup stops with a reason: the same second twice, nothing to save, a missing folder, a classic key")
    func refusals() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let setup = try await setUp()
        defer { setup.base.remove() }
        let runner = BackupRunner(age: tool)
        _ = try await runner.run(setup.request(date: date))
        await #expect(throws: BackupError.snapshotExists(SnapshotName.make(for: date))) {
            try await runner.run(setup.request(date: date))
        }
        await #expect(throws: BackupError.nothingToBackUp) {
            try await runner.run(setup.request(date: date + 1, presets: ["terraform"]))
        }
        let missing = setup.base.url.appending(path: "gone", directoryHint: .isDirectory)
        var request = setup.request(date: date + 2)
        request.roots = [WatchedRoot(id: setup.folderID, url: missing)]
        let gone = request
        await #expect(throws: BackupError.missingFolder(missing.path(percentEncoded: false))) {
            try await runner.run(gone)
        }
        var classic = setup.request(date: date + 3)
        classic.recipient = "age1" + String(repeating: "q", count: 58)
        let refused = classic
        await #expect(throws: BackupError.encryption(.notPostQuantum)) {
            try await runner.run(refused)
        }
        #expect(try setup.snapshotNames().count == 1)
    }
}
