// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/History/HistoryTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// A file's history: its versions across backups, the lines that changed, and the values hidden until asked for.
@Suite("File history")
struct HistoryTests {
    private let tool = AgeTool(folder: TestPaths.ageFolder)

    static func entry(_ name: String, _ contents: Data) -> TarEntry {
        TarEntry(name: name, mode: 0o600, modified: Date(timeIntervalSince1970: 1_790_000_000), contents: contents)
    }

    static func snapshot(_ day: Int, at url: URL? = nil) -> SnapshotFile {
        SnapshotFile(
            mac: "Studio",
            url: url ?? URL(filePath: "/backups/env-\(day).tar.gz.age"),
            date: Date(timeIntervalSince1970: TimeInterval(day)),
            bytes: 1
        )
    }

    @Test("Values are hidden, and names left to read, exactly as the shared cases say")
    func hidden() throws {
        let vectors = try HistoryVectors.load()
        #expect(HiddenValues.dots == vectors.hidden)
        #expect(!vectors.lines.isEmpty)
        for item in vectors.lines {
            #expect(HiddenValues.hide(item.line) == item.hidden, "the line \(item.line)")
        }
    }

    @Test("Lines are cut, and changes marked, exactly as the shared cases say")
    func changes() throws {
        let vectors = try HistoryVectors.load()
        for item in vectors.texts {
            #expect(TextLines.of(item.text) == item.lines, "the text \(item.text)")
            #expect(TextLines.of(Data(item.text.utf8)) == item.lines)
        }
        #expect(!vectors.changes.isEmpty)
        for item in vectors.changes {
            let found = LineChanges(from: item.old, to: item.new)
            #expect(found.removed == item.removed, "from \(item.old) to \(item.new)")
            #expect(found.added == item.added, "from \(item.old) to \(item.new)")
        }
    }

    @Test("A very long file is compared by what its lines say, and what is not text has no lines")
    func longAndBinary() {
        let old = (0..<2100).map { "old \($0)" } + ["shared"]
        let new = ["shared"] + (0..<2100).map { "new \($0)" }
        let found = LineChanges(from: old, to: new)
        #expect(found.removed == Set(0..<2100))
        #expect(found.added == Set(1...2100))
        #expect(TextLines.of(Data([0x30, 0x82, 0x00, 0x04])) == nil)
        #expect(TextLines.of(Data([0xFF, 0xFE, 0x41])) == nil)
    }

    @Test("A version starts where the contents change, and the file that changed last comes first")
    func versions() throws {
        let vectors = try HistoryVectors.load()
        #expect(!vectors.histories.isEmpty)
        for item in vectors.histories {
            let backups = item.snapshots.map { snapshot in
                (
                    snapshot: Self.snapshot(snapshot.date),
                    entries: snapshot.files.map { Self.entry($0.key, Data($0.value.utf8)) }
                )
            }
            let found = FileHistory.of(backups).map { file in
                HistoryVectors.HistoryCase.File(
                    name: file.name,
                    versions: file.versions.map {
                        .init(
                            date: Int($0.snapshot.date.timeIntervalSince1970),
                            contents: String(decoding: $0.entry.contents, as: UTF8.self)
                        )
                    }
                )
            }
            #expect(found == item.files)
        }
    }

    @Test("A history knows its file's own name, how often it changed, and where it goes back to")
    func history() throws {
        let files = FileHistory.of([
            (Self.snapshot(1), [Self.entry("Developer/app/.env.local", Data("A=1".utf8))]),
            (Self.snapshot(2), [Self.entry("Developer/app/.env.local", Data("A=2".utf8))]),
        ])
        let file = try #require(files.first)
        #expect(file.fileName == ".env.local")
        #expect(file.changes == 1)
        #expect(file.versions.map(\.lines) == [["A=1"], ["A=2"]])
        let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
        let place = file.location(home: home).path(percentEncoded: false)
        #expect(place == "/Users/someone/Developer/app/.env.local")
    }

    /// Saves a backup of one file holding `text`, encrypted to `recipient`.
    private func save(_ text: String, day: Int, to recipient: String, in base: TemporaryFolder) async throws
        -> SnapshotFile {
        let file = try base.write(Data(), to: "env-\(day).age")
        let handle = try FileHandle(forWritingTo: file)
        let entries = [Self.entry("Developer/app/.env", Data(text.utf8))]
        try await tool.encrypt(Gzip.compress(TarArchive.make(entries)), to: recipient, writingTo: handle)
        try handle.close()
        return Self.snapshot(day, at: file)
    }

    @Test("Backups open with one key, several at a time; ones made with another key or damaged are counted")
    func read() async throws {
        try #require(TestPaths.ageIsBuilt, TestPaths.ageMissing)
        let base = try TemporaryFolder()
        defer { base.remove() }
        let key = try await tool.generateKey()
        let other = try await tool.generateKey()
        var snapshots: [SnapshotFile] = []
        for day in 1...7 {
            snapshots.append(try await save("A=\(day / 3)\n", day: day, to: key.recipient, in: base))
        }
        snapshots.append(try await save("A=other\n", day: 8, to: other.recipient, in: base))
        snapshots.append(Self.snapshot(9, at: try base.write(Data("not age".utf8), to: "env-9.age")))
        snapshots.append(Self.snapshot(10, at: base.url.appending(path: "gone.age")))
        let reader = HistoryReader(opener: SnapshotOpener(age: tool))
        let steps = Steps()
        let reading = try await reader.read(snapshots, identity: key.identity) { done in
            await steps.add(done)
        }
        #expect(reading.opened == 7)
        #expect(reading.withOtherKey == 1)
        #expect(reading.unreadable == 2)
        let dates = reading.files.first?.versions.map { Int($0.snapshot.date.timeIntervalSince1970) }
        #expect(dates == [1, 3, 6])
        let seen = await steps.seen
        #expect(seen == Array(1...10))
        await #expect(throws: AgeError.wrongKey) {
            try await reader.read(Array(snapshots.prefix(7)), identity: other.identity) { _ in }
        }
        await #expect(throws: AgeError.invalidKey) {
            try await reader.read(snapshots, identity: "not a key") { _ in }
        }
    }

    /// The steps a reader told, in order.
    private actor Steps {
        private(set) var seen: [Int] = []

        func add(_ step: Int) {
            seen.append(step)
        }
    }
}
