// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/Stash/StashTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The plain copies a restore keeps: made before anything is replaced, found again without a path in the settings,
/// and removed or put back.
@Suite("Stashed copies")
struct StashTests {
    /// Whole seconds, the precision every file system keeps.
    static let date = Date(timeIntervalSince1970: 1_798_000_000)
    static let saved = Date(timeIntervalSince1970: 1_790_000_000)

    /// A home folder with two files of a project, and the folder Envsurance watches.
    struct Place {
        let base: TemporaryFolder
        let home: URL
        let root: WatchedRoot
        let env: URL
        let local: URL

        init() throws {
            base = try TemporaryFolder()
            try base.write(["home/Developer/app/.env": "A=now\n", "home/Developer/app/.env.local": "B=now\n"])
            home = base.url.appending(path: "home", directoryHint: .isDirectory)
            root = WatchedRoot(id: UUID(), url: home.appending(path: "Developer", directoryHint: .isDirectory))
            env = home.appending(path: "Developer/app/.env", directoryHint: .notDirectory)
            local = home.appending(path: "Developer/app/.env.local", directoryHint: .notDirectory)
            for (file, mode) in [(env, 0o644), (local, 0o600)] {
                try FileManager.default.setAttributes(
                    [.posixPermissions: mode, .modificationDate: StashTests.saved],
                    ofItemAtPath: file.path(percentEncoded: false)
                )
            }
        }

        func make(in place: Stash.Place = .besideFiles) throws -> Stash.Made {
            try Stash.make(
                of: [env, local], in: place, roots: [root], home: home, backup: StashTests.saved, date: StashTests.date
            )
        }

        func names(in folder: URL) throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
        }
    }

    static func mode(of file: URL) throws -> Int? {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
        return attributes[.posixPermissions] as? Int
    }

    static func modified(_ file: URL) throws -> Date? {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
        return attributes[.modificationDate] as? Date
    }

    @Test("Copies are named, and their files known again, as the shared cases say")
    func names() throws {
        let vectors = try HistoryVectors.load()
        for item in vectors.stashed {
            #expect(StashName.make(for: item.name, number: item.number) == item.stashed)
        }
        for item in vectors.originals {
            #expect(StashName.original(of: item.name) == item.original, "the name \(item.name)")
        }
    }

    @Test("A copy beside its file holds what the file held, for the user alone, and the settings keep no path")
    func besideFiles() throws {
        let place = try Place()
        defer { place.base.remove() }
        let made = try place.make()
        let folder = place.env.deletingLastPathComponent()
        #expect(try place.names(in: folder) == [".env", ".env.local", ".env.local.stashed", ".env.stashed"])
        #expect(made.copies.map(\.original) == [place.env, place.local])
        #expect(made.copies.map(\.mode) == [0o644, 0o600])
        for copy in made.copies {
            #expect(try Data(contentsOf: copy.url) == Data(contentsOf: copy.original))
            #expect(try Self.mode(of: copy.url) == 0o600)
            #expect(try Self.modified(copy.url) == Self.saved)
        }
        let kept = try String(decoding: JSONEncoder().encode(made.check), as: UTF8.self)
        #expect(!kept.contains("env"))
        #expect(!kept.contains("app"))
        // A second restore before the first is checked: its copies take the next number.
        let second = try place.make()
        #expect(second.copies.map(\.url.lastPathComponent) == [".env.stashed-2", ".env.local.stashed-2"])
    }

    @Test("Copies are found again after a relaunch; one the user moved, and a file of theirs, are not among them")
    func foundAgain() async throws {
        let place = try Place()
        defer { place.base.remove() }
        let made = try place.make()
        try place.base.write(["home/Developer/app/mine.stashed": "mine", "home/Developer/other/.env.stashed": "mine"])
        let found = try await Stash.find(made.check, roots: [place.root], picked: nil, home: place.home)
        #expect(Set(found.map(\.url.lastPathComponent)) == [".env.stashed", ".env.local.stashed"])
        #expect(Set(found.map(\.original.lastPathComponent)) == [".env", ".env.local"])
        let copy = found.first { $0.original.lastPathComponent == ".env" }
        #expect(copy?.mode == 0o644)
        try FileManager.default.moveItem(at: made.copies[0].url, to: place.home.appending(path: "Developer/moved"))
        let left = try await Stash.find(made.check, roots: [place.root], picked: nil, home: place.home)
        #expect(left.map(\.url.lastPathComponent) == [".env.local.stashed"])
        let elsewhere = WatchedRoot(id: UUID(), url: place.root.url)
        let none = try await Stash.find(made.check, roots: [elsewhere], picked: nil, home: place.home)
        #expect(none.isEmpty)
    }

    @Test("Putting the copies back brings the files' contents, permissions and time back, and removes the copies")
    func putBack() throws {
        let place = try Place()
        defer { place.base.remove() }
        let made = try place.make()
        let restored = TarEntry(name: "x", mode: 0o600, modified: Self.date, contents: Data("A=restored\n".utf8))
        try Restorer.write(restored, to: place.env)
        try Stash.putBack(made.copies, base: nil)
        #expect(try Data(contentsOf: place.env) == Data("A=now\n".utf8))
        #expect(try Self.mode(of: place.env) == 0o644)
        #expect(try Self.modified(place.env) == Self.saved)
        #expect(try place.names(in: place.env.deletingLastPathComponent()) == [".env", ".env.local"])
    }

    @Test("Removing the copies leaves the restored files as they are, and a copy that is gone is no failure")
    func remove() throws {
        let place = try Place()
        defer { place.base.remove() }
        let made = try place.make()
        try Data("A=restored\n".utf8).write(to: place.env)
        try FileManager.default.removeItem(at: made.copies[1].url)
        try Stash.remove(made.copies, base: nil)
        #expect(try Data(contentsOf: place.env) == Data("A=restored\n".utf8))
        #expect(try place.names(in: place.env.deletingLastPathComponent()) == [".env", ".env.local"])
    }

    @Test("Copies in a folder the user picked sit in a new one there, under each file's path, and go with it")
    func inFolder() async throws {
        let place = try Place()
        defer { place.base.remove() }
        let url = try place.base.folder("home/Desktop/Old versions")
        let picked = PickedFolder(path: url.path(percentEncoded: false), bookmark: Data())
        let made = try place.make(in: .folder(picked, url: url))
        let folder = try #require(made.check.folder)
        let base = url.appending(path: folder.name, directoryHint: .isDirectory)
        #expect(folder.name == "Envsurance stash \(SnapshotName.stamp(for: Self.date, timeZone: .current))")
        #expect(try Self.mode(of: base) == 0o700)
        #expect(try place.names(in: base.appending(path: "Developer/app")) == [".env.local.stashed", ".env.stashed"])
        #expect(try place.names(in: place.env.deletingLastPathComponent()) == [".env", ".env.local"])
        let found = try await Stash.find(made.check, roots: [place.root], picked: url, home: place.home)
        #expect(Set(found.map(\.original)) == [place.env, place.local])
        #expect(Set(found.map(\.mode)) == [0o644, 0o600])
        try Data("A=restored\n".utf8).write(to: place.env)
        try Stash.putBack(found, base: base)
        #expect(try Data(contentsOf: place.env) == Data("A=now\n".utf8))
        #expect(try place.names(in: url).isEmpty)
        let gone = try await Stash.find(made.check, roots: [place.root], picked: url, home: place.home)
        #expect(gone.isEmpty)
    }

    @Test("A folder of copies the user put something in stays when the copies go")
    func folderWithMore() throws {
        let place = try Place()
        defer { place.base.remove() }
        let url = try place.base.folder("home/Desktop")
        let made = try place.make(in: .folder(PickedFolder(path: "", bookmark: Data()), url: url))
        let base = url.appending(path: try #require(made.check.folder).name, directoryHint: .isDirectory)
        try Data("n".utf8).write(to: base.appending(path: "notes.txt"))
        try Stash.remove(made.copies, base: base)
        #expect(try place.names(in: base).contains("notes.txt"))
    }

    @Test("When one file can't be copied, no copy is left and the restore hears which file it was")
    func allOrNone() throws {
        let place = try Place()
        defer { place.base.remove() }
        let gone = place.home.appending(path: "Developer/app/gone.env", directoryHint: .notDirectory)
        #expect(throws: RestoreError.notStashed(gone.path(percentEncoded: false))) {
            try Stash.make(
                of: [place.env, gone], in: .besideFiles, roots: [place.root], home: place.home, backup: Self.saved,
                date: Self.date
            )
        }
        #expect(try place.names(in: place.env.deletingLastPathComponent()) == [".env", ".env.local"])
        let outside = WatchedRoot(id: UUID(), url: place.home.appending(path: "Other", directoryHint: .isDirectory))
        #expect(throws: RestoreError.self) {
            try Stash.make(
                of: [place.env], in: .besideFiles, roots: [outside], home: place.home, backup: Self.saved,
                date: Self.date
            )
        }
        #expect(try place.names(in: place.env.deletingLastPathComponent()) == [".env", ".env.local"])
    }

    @Test("No backup takes a stashed copy, whatever the user chose to save")
    func neverBackedUp() throws {
        let place = try Place()
        defer { place.base.remove() }
        _ = try place.make()
        let everything = Selection(presetIDs: Presets.all.map(\.id), patterns: ["app/", "*"], skips: [])
        let files = try FileScanner(rules: everything.rules).scan([place.root.url]).files
        #expect(Set(files.map(\.url.lastPathComponent)) == [".env", ".env.local"])
    }
}
