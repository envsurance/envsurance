// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/SettingsTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The settings file: saved and read back whole, never read from a later version, and moved aside when it
/// cannot be read. And the names the app writes into it.
@Suite("Settings")
struct SettingsTests {
    @Test("Saved settings read back exactly")
    func roundTrip() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let store = SettingsStore(file: base.url.appending(path: "Envsurance/settings.json"))
        #expect(try store.load() == nil)

        var settings = Settings()
        let folder = PickedFolder(path: "/Users/someone/Developer", bookmark: Data([1, 2, 3]))
        settings.folders = [folder]
        settings.selection = Selection(presetIDs: ["env"], patterns: ["*.secret"], skips: ["old/"])
        settings.leftOut = [LeftOut(folderID: folder.id, path: ["legacy"])]
        settings.destination = Destination(
            service: .iCloudDrive,
            folder: PickedFolder(path: "/Users/someone/Library/Mobile Documents", bookmark: Data([4])),
            macFolderName: "Studio"
        )
        settings.schedule = Schedule(mode: .setTime, intervalMinutes: 360, days: .weekdays, hour: 9, minute: 30)
        settings.recipient = "age1pq1example"
        settings.earlierKeys = [
            EarlierKey(name: "Envsurance key 0A1B 2C3D", until: Date(timeIntervalSince1970: 1_799_000_000)),
        ]
        settings.loginItemIsHeld = true
        settings.notifyOnFailure = true
        settings.setupComplete = true
        settings.lastBackup = BackupRecord(
            date: Date(timeIntervalSince1970: 1_800_000_000),
            fileName: "env-2027-01-15_08-00-00.tar.gz.age",
            files: 75,
            projects: 7,
            fingerprint: String(repeating: "a", count: 64)
        )
        let stashes = PickedFolder(path: "/Users/someone/Desktop/Old", bookmark: Data([5]))
        settings.stashesReplacedFiles = false
        settings.stashFolder = stashes
        settings.restoreChecks = [
            RestoreCheck(
                restored: Date(timeIntervalSince1970: 1_800_000_100),
                backup: Date(timeIntervalSince1970: 1_800_000_000),
                folder: StashFolder(picked: stashes, name: "Envsurance stash 2027-01-15_08-01-40"),
                copies: [StashedCopy(place: String(repeating: "b", count: 64), mode: 0o644)]
            ),
        ]
        try store.save(settings)
        #expect(try store.load() == settings)
        #expect(folder.name == "Developer")
    }

    @Test("A settings file from a later version is refused, and left as it is")
    func newerVersion() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let file = base.url.appending(path: "settings.json")
        // One past the version this build writes, so the file stays from a later version when that version rises.
        let later = Settings.currentVersion + 1
        let text = Data(#"{"version": \#(later), "somethingNew": true}"#.utf8)
        try text.write(to: file)
        #expect(throws: SettingsError.newerVersion(later)) {
            try SettingsStore(file: file).load()
        }
        #expect(try Data(contentsOf: file) == text)
    }

    @Test("A file that is not settings is unreadable, and can be moved aside")
    func unreadable() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let file = base.url.appending(path: "settings.json")
        try Data("not json".utf8).write(to: file)
        let store = SettingsStore(file: file)
        let error = #expect(throws: SettingsError.self) {
            try store.load()
        }
        guard case .unreadable(_)? = error else {
            Issue.record("expected an unreadable file, got \(String(describing: error))")
            return
        }
        let aside = try store.moveAside(now: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(aside.lastPathComponent.hasPrefix("settings-unreadable-"))
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        #expect(try store.load() == nil)
    }

    @Test("A schedule outside what setup offers comes back to the nearest choice")
    func scheduleNormalized() {
        let odd = Schedule(mode: .interval, intervalMinutes: 50, days: .fridays, hour: 30, minute: -3).normalized
        #expect(odd.intervalMinutes == 60)
        #expect(odd.hour == 23)
        #expect(odd.minute == 0)
        #expect(Schedule(intervalMinutes: 100_000).normalized.intervalMinutes == 1440)
        #expect(Schedule().normalized == Schedule())
    }

    @Test("Snapshot names and Mac folder names have the shapes the format sets")
    func names() throws {
        let madrid = try #require(TimeZone(identifier: "Europe/Madrid"))
        let utc = try #require(TimeZone(identifier: "UTC"))
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(SnapshotName.make(for: date, timeZone: madrid) == "env-2027-01-15_09-00-00.tar.gz.age")
        #expect(SnapshotName.stamp(for: date, timeZone: utc) == "2027-01-15_08-00-00")
        #expect(Destination.folderName(forMacNamed: "Josh's MacBook Pro") == "Josh's MacBook Pro")
        #expect(Destination.folderName(forMacNamed: " a/b:c ") == "a-b-c")
        #expect(Destination.folderName(forMacNamed: "..hidden") == "hidden")
        #expect(Destination.folderName(forMacNamed: "  ") == "Mac")
        let destination = Destination(
            service: .other,
            folder: PickedFolder(path: "/x", bookmark: Data()),
            macFolderName: "Studio"
        )
        let folder = destination.snapshotFolder(in: URL(filePath: "/x", directoryHint: .isDirectory))
        #expect(folder.path(percentEncoded: false).hasSuffix("/x/Envsurance/Studio/"))
    }

    /// What each version of the settings after the first one added.
    static let added = [
        2: [
            "lastCheck", "history", "knownFiles", "knownGroups", "knownFolders", "announcedGroups",
            "notifyAboutArrivals", "supportAskedAt", "supportNeverAsk",
        ],
        3: ["stashesReplacedFiles", "stashFolder", "restoreChecks", "earlierKeys", "loginItemIsHeld"],
    ]

    @Test("An earlier file reads with everything added since at its start, and is saved as this version",
          arguments: 1..<Settings.currentVersion)
    func earlierVersion(_ version: Int) throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let store = SettingsStore(file: base.url.appending(path: "Envsurance/settings.json"))
        var settings = Settings()
        settings.setupComplete = true
        settings.recipient = "age1pq1example"
        try store.save(settings)
        let data = try Data(contentsOf: store.file)
        let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        var object = try #require(parsed)
        for (addedIn, keys) in Self.added where addedIn > version {
            for key in keys {
                object.removeValue(forKey: key)
            }
        }
        object["version"] = version
        try JSONSerialization.data(withJSONObject: object).write(to: store.file)
        let found = try store.load()
        let loaded = try #require(found)
        #expect(loaded.version == Settings.currentVersion)
        #expect(loaded.recipient == "age1pq1example")
        #expect(loaded.knownGroups == nil)
        #expect(loaded.knownFolders == nil)
        #expect(loaded.notifyAboutArrivals)
        #expect(loaded.history.isEmpty)
        #expect(loaded.stashesReplacedFiles)
        #expect(loaded.stashFolder == nil)
        #expect(loaded.restoreChecks.isEmpty)
        #expect(loaded.earlierKeys.isEmpty)
        #expect(!loaded.loginItemIsHeld)
        try store.save(loaded)
        let written = try JSONSerialization.jsonObject(with: Data(contentsOf: store.file)) as? [String: Any]
        #expect((written?["version"] as? Int) == Settings.currentVersion)
    }

    /// A record of a snapshot taken at `seconds`, named in `timeZone`.
    private func record(at seconds: TimeInterval, timeZone: TimeZone) -> BackupRecord {
        let date = Date(timeIntervalSince1970: seconds)
        let name = SnapshotName.make(for: date, timeZone: timeZone)
        return BackupRecord(date: date, fileName: name, files: 1, projects: 1, fingerprint: name)
    }

    @Test("Each snapshot names the key it opens with, through two resets and a change of time zone")
    func earlierKeys() throws {
        let madrid = try #require(TimeZone(identifier: "Europe/Madrid"))
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        var settings = Settings()
        settings.destination = Destination(
            service: .other,
            folder: PickedFolder(path: "/x", bookmark: Data()),
            macFolderName: "Studio"
        )
        settings.recipient = "age1pq1first"
        let first = record(at: 1_800_000_000.2, timeZone: madrid)
        settings.remember(first)
        let second = record(at: 1_800_000_600.7, timeZone: madrid)
        settings.takeKey("age1pq1second", savedFirst: second)
        #expect(settings.recipient == "age1pq1second")
        #expect(settings.lastBackup == second)
        #expect(settings.history == [first, second])
        let third = record(at: 1_800_001_200, timeZone: madrid)
        settings.takeKey("age1pq1third", savedFirst: third)
        let names = ["age1pq1first", "age1pq1second"].map { KeySlot.suggestedName(recipient: $0) }
        #expect(settings.earlierKeys.map(\.name) == names)

        /// The snapshot of `record` as a list reads it in `timeZone`, from the folder of `mac`.
        func listed(_ record: BackupRecord, in timeZone: TimeZone, mac: String = "Studio") throws -> SnapshotFile {
            let date = try #require(SnapshotName.date(of: record.fileName, timeZone: timeZone))
            return SnapshotFile(mac: mac, url: URL(filePath: "/x/\(record.fileName)"), date: date, bytes: 1)
        }
        for zone in [madrid, tokyo] {
            let found = try [first, second, third].map { try settings.earlierKey(for: listed($0, in: zone))?.name }
            #expect(found == [names[0], names[1], nil])
        }
        let all = try [first, second, third].map { try settings.keyName(for: listed($0, in: madrid)) }
        #expect(all == names + [KeySlot.suggestedName(recipient: "age1pq1third")])
        #expect(try settings.earlierKey(for: listed(first, in: madrid, mac: "Laptop")) == nil)
        #expect(try settings.keyName(for: listed(third, in: madrid, mac: "Laptop")) == nil)
        // Nothing is claimed of a snapshot this Mac doesn't remember: a Mac of the same name may have saved it before.
        settings.history = [third]
        #expect(try settings.earlierKey(for: listed(first, in: madrid)) == nil)
        #expect(try settings.keyName(for: listed(first, in: madrid)) == nil)
    }

    @Test("History keeps the newest snapshots up to its limit")
    func historyLimit() {
        var settings = Settings()
        for number in 0..<(Settings.historyLimit + 3) {
            settings.remember(
                BackupRecord(
                    date: Date(timeIntervalSince1970: TimeInterval(number)),
                    fileName: "env-\(number).tar.gz.age",
                    files: 1,
                    projects: 1,
                    fingerprint: ""
                )
            )
        }
        #expect(settings.history.count == Settings.historyLimit)
        #expect(settings.history.first?.fileName == "env-3.tar.gz.age")
    }
}
