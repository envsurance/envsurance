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
        try store.save(settings)
        #expect(try store.load() == settings)
        #expect(folder.name == "Developer")
    }

    @Test("A settings file from a later version is refused, and left as it is")
    func newerVersion() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let file = base.url.appending(path: "settings.json")
        let text = Data(#"{"version": 2, "somethingNew": true}"#.utf8)
        try text.write(to: file)
        #expect(throws: SettingsError.newerVersion(2)) {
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
}
