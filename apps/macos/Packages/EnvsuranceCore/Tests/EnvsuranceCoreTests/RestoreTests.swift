// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/RestoreTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// Restoring: reading gzip and tar back, comparing each file with the Mac, writing files back in place or into a
/// new folder, opening a snapshot with its key through a pipe, and the snapshot a restore saves to be undone.
@Suite("Restore")
struct RestoreTests {
    private let tool = AgeTool(folder: TestPaths.ageFolder)
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    private func entry(_ name: String, _ text: String, mode: Int = 0o600) -> TarEntry {
        TarEntry(name: name, mode: mode, modified: date, contents: Data(text.utf8))
    }

    @Test("gzip from Envsurance and from gzip itself reads back, and damage is caught")
    func gunzip() async throws {
        let data = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 7) })
        let ours = try Gzip.compress(data)
        #expect(try Gunzip.decompress(ours) == data)
        #expect(try Gunzip.decompress(Gzip.compress(Data())) == Data())
        let base = try TemporaryFolder()
        defer { base.remove() }
        let file = try base.write(data, to: "data.bin")
        // gzip -c keeps the file's name in the header, and -n leaves it out: both read the same.
        for flags in [["-c"], ["-c", "-n"]] {
            let made = try await Shell.run("/usr/bin/gzip", flags + [file.path(percentEncoded: false)])
            try #require(made.status == 0)
            #expect(try Gunzip.decompress(made.output) == data)
        }
        // A changed checksum in the trailer: the data no longer matches it.
        var damaged = ours
        damaged[damaged.count - 8] ^= 0x01
        #expect(throws: Gunzip.Failure.checksumMismatch) {
            try Gunzip.decompress(damaged)
        }
        // A changed byte in the middle of the stream.
        var broken = ours
        broken[broken.count / 2] ^= 0xFF
        #expect(throws: Gunzip.Failure.self) {
            try Gunzip.decompress(broken)
        }
        #expect(throws: Gunzip.Failure.notGzip) {
            try Gunzip.decompress(Data("hello".utf8))
        }
    }

    @Test("tar reads back what Envsurance writes and what tar on macOS makes, folders passed over")
    func tarReader() async throws {
        let deep = String(repeating: "deep/", count: 30) + "key.pem"
        let entries = [
            entry("Developer/app/.env", "A=1\n"),
            entry(deep, "PEM\n", mode: 0o644),
            entry("Développement/clé.env", ""),
        ]
        #expect(try TarReader.entries(in: TarArchive.make(entries)) == entries)

        let base = try TemporaryFolder()
        defer { base.remove() }
        let long = "tree/" + String(repeating: "folder-", count: 20) + "/x.env"
        try base.write(["tree/app/.env": "A=1\n", "tree/app/config/keys/server.pem": "PEM\n", long: "X=1\n"])
        let made = try await Shell.run(
            "/usr/bin/tar",
            ["-c", "-f", "-", "-C", base.url.path(percentEncoded: false), "tree"]
        )
        try #require(made.status == 0)
        let read = try TarReader.entries(in: made.output)
        let names = read.map(\.name).sorted()
        #expect(names == ["tree/app/.env", "tree/app/config/keys/server.pem", long].sorted())
        let found = read.first { $0.name == "tree/app/config/keys/server.pem" }
        let server = try #require(found)
        #expect(server.contents == Data("PEM\n".utf8))
    }

    @Test("A name that would leave the folder it is restored into is refused, and so is a link")
    func refusals() async throws {
        #expect(throws: TarReader.Failure.unsafeName("../outside.env")) {
            try TarReader.entries(in: TarArchive.make([entry("../outside.env", "X")]))
        }
        #expect(throws: TarReader.Failure.unsafeName("/etc/x.env")) {
            try TarReader.entries(in: TarArchive.make([entry("/etc/x.env", "X")]))
        }
        #expect(try TarReader.safeName("./a//b/./c.env") == "a/b/c.env")
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write(["tree/real.env": "A=1\n"])
        try FileManager.default.createSymbolicLink(
            at: base.url.appending(path: "tree/link.env"),
            withDestinationURL: base.url.appending(path: "tree/real.env")
        )
        let made = try await Shell.run(
            "/usr/bin/tar",
            ["-c", "-f", "-", "-C", base.url.path(percentEncoded: false), "tree"]
        )
        try #require(made.status == 0)
        #expect(throws: TarReader.Failure.self) {
            try TarReader.entries(in: made.output)
        }
    }

    @Test("Each file compares with this Mac: the same, changed, missing, or out of reach")
    func compare() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write([
            "home/Developer/app/.env": "A=1\n",
            "home/Developer/app/.env.local": "B=changed\n",
            "home/Other/x.env": "X\n",
        ])
        let home = base.url.appending(path: "home", directoryHint: .isDirectory)
        let entries = [
            entry("Developer/app/.env", "A=1\n"),
            entry("Developer/app/.env.local", "B=1\n"),
            entry("Developer/app/gone.env", "G=1\n"),
            entry("Other/x.env", "X\n"),
        ]
        let reachable = [home.appending(path: "Developer", directoryHint: .isDirectory)]
        let items = RestoreItem.compare(entries, home: home, reachable: reachable)
        #expect(items.map(\.state) == [.same, .changed, .missing, .noAccess])
        #expect(items.map(\.isTickedAtFirst) == [false, true, true, false])
        let everywhere = RestoreItem.compare(entries, home: home, reachable: nil)
        #expect(everywhere.map(\.state) == [.same, .changed, .missing, .same])
        let outside = RestoreItem.compare([entry("_outside_home/opt/app/.env", "O")], home: home, reachable: nil)
        let places = outside.map { $0.location.path(percentEncoded: false) }
        #expect(places == ["/opt/app/.env"])
    }

    @Test("Setup's restore asks for folders as soon as a file lies outside them; elsewhere a ticked one asks")
    func needsFolders() {
        let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
        let entries = [entry("Developer/app/.env", "A=1\n"), entry("Developer/app/.env.local", "B=1\n")]
        // A new Mac: no folder is allowed yet, so every file is out of reach and none is ticked.
        let items = RestoreItem.compare(entries, home: home, reachable: [])
        let ticked = Set(items.filter(\.isTickedAtFirst).map(\.id))
        #expect(items.map(\.state) == [.noAccess, .noAccess])
        #expect(ticked.isEmpty)
        #expect(RestoreItem.needsFolders(for: items, ticked: ticked, canAllow: true))
        #expect(!RestoreItem.needsFolders(for: items, ticked: ticked, canAllow: false))
        #expect(RestoreItem.needsFolders(for: items, ticked: ["Developer/app/.env"], canAllow: false))
        // With the folder allowed, nothing more is asked.
        let developer = home.appending(path: "Developer", directoryHint: .isDirectory)
        let reached = RestoreItem.compare(entries, home: home, reachable: [developer])
        #expect(reached.map(\.state) == [.missing, .missing])
        #expect(!RestoreItem.needsFolders(for: reached, ticked: [], canAllow: true))
    }

    @Test("Files go back in place with their permissions and time, and a new folder leaves the Mac's files alone")
    func restoreFiles() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write(["home/Developer/app/.env.local": "B=changed\n"])
        let home = base.url.appending(path: "home", directoryHint: .isDirectory)
        let local = home.appending(path: "Developer/app/.env.local")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o644],
            ofItemAtPath: local.path(percentEncoded: false)
        )
        let entries = [entry("Developer/app/.env.local", "B=1\n"), entry("Developer/app/new/gone.env", "G=1\n")]
        let items = RestoreItem.compare(entries, home: home, reachable: nil)
        #expect(try Restorer.putBack(items) == 2)
        for item in items {
            let path = item.location.path(percentEncoded: false)
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            #expect(try Data(contentsOf: item.location) == item.entry.contents)
            #expect((attributes[.posixPermissions] as? Int) == 0o600)
            #expect((attributes[.modificationDate] as? Date) == date)
        }
        let folder = local.deletingLastPathComponent().path(percentEncoded: false)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: folder)
        let leftOver = leftovers.contains { $0.hasSuffix(".restoring") }
        #expect(!leftOver)

        try Data("B=now\n".utf8).write(to: local)
        let copies = try base.folder("copies")
        let first = try Restorer.copy(entries, into: copies, date: date)
        let second = try Restorer.copy(entries, into: copies, date: date)
        let stamp = SnapshotName.stamp(for: date, timeZone: .current)
        #expect(first.lastPathComponent == "Envsurance restore \(stamp)")
        #expect(second.lastPathComponent == "Envsurance restore \(stamp) 2")
        #expect(try Data(contentsOf: first.appending(path: "Developer/app/.env.local")) == Data("B=1\n".utf8))
        #expect(try Data(contentsOf: local) == Data("B=now\n".utf8))
    }

    @Test("A snapshot opens with its key through a pipe, larger than a pipe holds, and another key is told apart")
    func openWithKey() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let base = try TemporaryFolder()
        defer { base.remove() }
        let key = try await tool.generateKey()
        let other = try await tool.generateKey()
        // Random-looking bytes do not compress, so the archive is larger than a pipe holds.
        let noise = Data((0..<300_000).map { UInt8(truncatingIfNeeded: ($0 &* 2_654_435_761) >> 13) })
        let entries = [
            entry("Developer/app/.env", "A=1\n"),
            TarEntry(name: "Developer/app/noise.bin", mode: 0o600, modified: date, contents: noise),
        ]
        let file = try base.write(Data(), to: "snapshot.age")
        let handle = try FileHandle(forWritingTo: file)
        try await tool.encrypt(Gzip.compress(TarArchive.make(entries)), to: key.recipient, writingTo: handle)
        try handle.close()
        let opened = try await tool.open(file, identity: key.identity)
        #expect(try TarReader.entries(in: Gunzip.decompress(opened)) == entries)
        await #expect(throws: AgeError.wrongKey) {
            try await tool.open(file, identity: other.identity)
        }
        await #expect(throws: AgeError.invalidKey) {
            try await tool.open(file, identity: "not a key")
        }
        let read = try await SnapshotOpener(age: tool).entries(of: file, identity: key.identity)
        #expect(read == entries)
    }

    @Test("What a snapshot holds that is not an archive is reported as damaged, and a missing one as not copied")
    func damagedSnapshot() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let base = try TemporaryFolder()
        defer { base.remove() }
        let key = try await tool.generateKey()
        let file = try base.write(Data(), to: "snapshot.age")
        let handle = try FileHandle(forWritingTo: file)
        try await tool.encrypt(Data("not an archive".utf8), to: key.recipient, writingTo: handle)
        try handle.close()
        let opener = SnapshotOpener(age: tool)
        await #expect(throws: RestoreError.damaged) {
            try await opener.entries(of: file, identity: key.identity)
        }
        let missing = base.url.appending(path: "gone.age")
        let refusal = await #expect(throws: RestoreError.self) {
            try await opener.entries(of: missing, identity: key.identity)
        }
        var isNotCopied = false
        if case .notCopied = refusal {
            isNotCopied = true
        }
        #expect(isNotCopied)
    }

    @Test("The snapshot a restore saves first holds exactly the files it replaces, and nothing when all are gone")
    func undoSnapshot() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write(["home/Developer/app/.env": "A=now\n", "home/Developer/app/other.env": "O=1\n"])
        let home = base.url.appending(path: "home", directoryHint: .isDirectory)
        let snapshots = base.url.appending(path: "Drive/Envsurance/Test Mac", directoryHint: .isDirectory)
        let key = try await tool.generateKey()
        let runner = BackupRunner(age: tool)
        let replaced = home.appending(path: "Developer/app/.env")
        let gone = home.appending(path: "Developer/app/gone.env")
        let record = try await runner.saveExact(
            [replaced, gone],
            home: home,
            snapshotFolder: snapshots,
            recipient: key.recipient,
            date: date
        )
        let saved = try #require(record)
        #expect(saved.files == 1)
        #expect(saved.isBeforeRestore == true)
        let opened = try await tool.open(snapshots.appending(path: saved.fileName), identity: key.identity)
        let names = try TarReader.entries(in: Gunzip.decompress(opened)).map(\.name)
        #expect(names == ["Developer/app/.env"])
        let nothing = try await runner.saveExact(
            [gone],
            home: home,
            snapshotFolder: snapshots,
            recipient: key.recipient,
            date: date.addingTimeInterval(1)
        )
        #expect(nothing == nil)
    }

    @Test("A restore saves first even a file too large for a backup, and stops at one it can't save")
    func undoSnapshotOfEverything() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let base = try TemporaryFolder()
        defer { base.remove() }
        let large = String(repeating: "x", count: Presets.maxFileBytes + 1)
        // A folder where a file should be: there, and not readable as a file.
        try base.write(["home/app/.env": large, "home/app/.env.local/file": "A=1\n"])
        let home = base.url.appending(path: "home", directoryHint: .isDirectory)
        let snapshots = base.url.appending(path: "Drive", directoryHint: .isDirectory)
        let key = try await tool.generateKey()
        let runner = BackupRunner(age: tool)
        let record = try await runner.saveExact(
            [home.appending(path: "app/.env")],
            home: home,
            snapshotFolder: snapshots,
            recipient: key.recipient,
            date: date
        )
        #expect(record?.files == 1)
        let folder = home.appending(path: "app/.env.local", directoryHint: .notDirectory)
        await #expect(throws: BackupError.notSavedFirst(folder.path(percentEncoded: false))) {
            try await runner.saveExact(
                [home.appending(path: "app/.env"), folder],
                home: home,
                snapshotFolder: snapshots,
                recipient: key.recipient,
                date: date.addingTimeInterval(1)
            )
        }
        let kept = try FileManager.default.contentsOfDirectory(atPath: snapshots.path(percentEncoded: false))
        #expect(kept.count == 1)
    }

    @Test("Snapshots list newest first across Macs, and only names that are a snapshot's count")
    func listing() throws {
        let madrid = try #require(TimeZone(identifier: "Europe/Madrid"))
        #expect(SnapshotName.date(of: SnapshotName.make(for: date, timeZone: madrid), timeZone: madrid) == date)
        #expect(SnapshotName.date(of: "env-2026-13-01_00-00-00.tar.gz.age", timeZone: madrid) == nil)
        #expect(SnapshotName.date(of: "env-2026-12-1_00-00-00.tar.gz.age", timeZone: madrid) == nil)
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write([
            "Envsurance/Mac A/env-2026-12-17_09-30-00.tar.gz.age": "a",
            "Envsurance/Mac B/env-2026-12-18_10-00-00.tar.gz.age": "bb",
            "Envsurance/Mac A/notes.txt": "n",
            "Envsurance/Mac A/env-2026-13-01_00-00-00.tar.gz.age": "x",
        ])
        let list = try SnapshotFile.list(in: base.url, timeZone: madrid)
        #expect(list.map(\.id) == [
            "Mac B/env-2026-12-18_10-00-00.tar.gz.age",
            "Mac A/env-2026-12-17_09-30-00.tar.gz.age",
        ])
        #expect(list.map(\.bytes) == [2, 1])
        let empty = try base.folder("empty")
        let none = try SnapshotFile.list(in: empty, timeZone: madrid)
        #expect(none.isEmpty)
    }

    @Test("A backup folder's service is told from where it is, for setup after a restore")
    func guessService() {
        let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
        func guess(_ path: String) -> CloudService {
            CloudService.guess(for: URL(filePath: "/Users/someone/" + path, directoryHint: .isDirectory), home: home)
        }
        #expect(guess("Library/Mobile Documents/com~apple~CloudDocs/Backups") == .iCloudDrive)
        #expect(guess("Library/CloudStorage/GoogleDrive-someone@example.com/My Drive") == .googleDrive)
        #expect(guess("Library/CloudStorage/Dropbox") == .dropbox)
        #expect(guess("Library/CloudStorage/OneDrive-Personal") == .oneDrive)
        #expect(guess("Library/CloudStorage/Box-Box") == .other)
        #expect(guess("Desktop/Backups") == .other)
    }

    @Test("Folders in iCloud Drive or a cloud provider's folder count as syncing, others do not")
    func syncedFolders() {
        let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
        let synced = [
            "/Users/someone/Library/CloudStorage/GoogleDrive-someone/My Drive",
            "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/Backups",
        ]
        let local = ["/Users/someone/Restored", "/Users/someone/Library/CloudStorageNot", "/Volumes/USB"]
        #expect(synced.map { SyncedFolder.isSyncedByPath(URL(filePath: $0), home: home) } == [true, true])
        #expect(local.map { SyncedFolder.isSyncedByPath(URL(filePath: $0), home: home) } == [false, false, false])
    }
}
