// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/History/LineSearchTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// Finding a variable or a value in the versions of a file, and the changes that touched it.
@Suite("Search in a file")
struct LineSearchTests {
    /// The history of one file whose versions hold `texts`, oldest first.
    private func file(_ texts: String...) throws -> FileHistory {
        let backups = texts.enumerated().map { place, text in
            (
                snapshot: HistoryTests.snapshot(place + 1),
                entries: [HistoryTests.entry("Developer/app/.env", Data(text.utf8))]
            )
        }
        return try #require(FileHistory.of(backups).first)
    }

    @Test("A name or a part of a value finds its lines, in capitals or not, whatever is typed around it")
    func finds() {
        let lines = ["# Payments", "STRIPE_KEY=sk_made_up_4242", "DATABASE_URL=postgres://localhost/app", ""]
        #expect(LineSearch("stripe").places(in: lines) == [1])
        #expect(LineSearch(" UP_4242\n").places(in: lines) == [1])
        #expect(LineSearch("a").places(in: lines) == [0, 1, 2])
        #expect(LineSearch("STRIPE_KEY=sk").places(in: lines) == [1])
        #expect(LineSearch("nothing").places(in: lines).isEmpty)
        // What only means something in a pattern is found as it is written.
        #expect(LineSearch(".*").places(in: lines).isEmpty)
        #expect(LineSearch("//").places(in: lines) == [2])
    }

    @Test("Spaces alone look for nothing, and then every line and every change is there")
    func empty() throws {
        let file = try file("A=1\n", "A=2\n", "A=3\n")
        let blank = try self.file("")
        for typed in ["", "  ", "\t\n"] {
            let search = LineSearch(typed)
            #expect(!search.isActive)
            #expect(search.places(in: ["A=1", ""]) == [0, 1])
            #expect(search.look(through: file).changes == [0, 1])
            // Also in a file without a single line.
            #expect(search.look(through: blank).isThere)
        }
        #expect(LineSearch() == LineSearch(" "))
    }

    @Test("Only the changes in which a line with it came, went or says something else")
    func changes() throws {
        let file = try file(
            "PORT=3000\n",
            "PORT=3000\nSTRIPE_KEY=one\n",
            "PORT=4000\nSTRIPE_KEY=one\n",
            "PORT=4000\nSTRIPE_KEY=two\n",
            "STRIPE_KEY=two\nPORT=4000\n",
            "PORT=4000\n"
        )
        #expect(LineSearch("stripe").look(through: file).changes == [0, 2, 4])
        #expect(LineSearch("port").look(through: file).changes == [1])
        // A value: it came with one change and went with another.
        #expect(LineSearch("two").look(through: file).changes == [2, 4])
        // Two of its lines traded places: each says the same, and together they don't.
        #expect(LineSearch("=").look(through: file).changes == [0, 1, 2, 3, 4])
        #expect(LineSearch("missing").look(through: file).changes.isEmpty)
    }

    @Test("A variable that is there and never changed is told from one that is in no version")
    func isThere() throws {
        let file = try file("PORT=3000\nMODE=dev\n", "PORT=4000\nMODE=dev\n", "MODE=dev\n")
        let mode = LineSearch("mode").look(through: file)
        #expect(mode.isThere && mode.changes.isEmpty)
        #expect(!LineSearch("stripe").look(through: file).isThere)
        // One that only an earlier version holds.
        let port = LineSearch("port").look(through: file)
        #expect(port.isThere && port.changes == [0, 1])
        let single = try self.file("MODE=dev\n")
        let once = LineSearch("mode").look(through: single)
        #expect(once.isThere && once.changes.isEmpty)
    }

    @Test("Among several files, only the ones in which a change touched it")
    func touched() {
        let texts = [
            ["app/.env": "STRIPE_KEY=one\n", "app/.env.local": "STRIPE_KEY=one\nPORT=1\n", "web/.env": "PORT=1\n"],
            ["app/.env": "STRIPE_KEY=two\n", "app/.env.local": "STRIPE_KEY=one\nPORT=2\n", "web/.env": "PORT=2\n"],
            ["app/.env": "STRIPE_KEY=two\n", "new/.env": "STRIPE_KEY=one\n"],
        ]
        let files = FileHistory.of(texts.enumerated().map { place, files in
            (
                snapshot: HistoryTests.snapshot(place + 1),
                entries: files.map { HistoryTests.entry("Developer/\($0.key)", Data($0.value.utf8)) }
            )
        })
        #expect(files.count == 4)
        // One holds it and never changed it, one never held it, and one came with it and has a single version.
        #expect(LineSearch("stripe").touched(among: files) == ["Developer/app/.env"])
        #expect(LineSearch("port").touched(among: files) == ["Developer/app/.env.local", "Developer/web/.env"])
        #expect(LineSearch("two").touched(among: files) == ["Developer/app/.env"])
        #expect(LineSearch("missing").touched(among: files).isEmpty)
        // Looking for nothing, every file that changed at all.
        #expect(LineSearch().touched(among: files).count == 3)
    }

    @Test("A version that isn't text has no line to find, and says nothing else")
    func binary() throws {
        let backups = [Data("KEY=1\n".utf8), Data([0x30, 0x82, 0x00, 0x04])].enumerated().map { place, contents in
            (
                snapshot: HistoryTests.snapshot(place + 1),
                entries: [HistoryTests.entry("Developer/app/key.p12", contents)]
            )
        }
        let file = try #require(FileHistory.of(backups).first)
        #expect(file.hasLines)
        #expect(LineSearch("key").look(through: file).changes == [0])
        let other = LineSearch("other").look(through: file)
        #expect(other.changes.isEmpty && !other.isThere)
        let store = FileHistory.of([(backups[1].snapshot, backups[1].entries)])
        #expect(store.map(\.hasLines) == [false])
    }
}
