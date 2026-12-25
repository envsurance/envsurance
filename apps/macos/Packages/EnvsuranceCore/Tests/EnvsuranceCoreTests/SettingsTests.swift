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
        3: ["stashesReplacedFiles", "stashFolder", "restoreChecks"],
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
        try store.save(loaded)
        let written = try JSONSerialization.jsonObject(with: Data(contentsOf: store.file)) as? [String: Any]
        #expect((written?["version"] as? Int) == Settings.currentVersion)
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
