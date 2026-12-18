// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/CoreTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// What the shared vectors do not cover: the size limit, the errors, and the built-in links.
@Suite("Scanner and links")
struct CoreTests {
    @Test("A file over the size limit is left out of a snapshot, one at the limit is kept")
    func sizeLimit() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        try Data(repeating: 0x78, count: Presets.maxFileBytes).write(to: base.url.appending(path: "a.env"))
        try Data(repeating: 0x78, count: Presets.maxFileBytes + 1).write(to: base.url.appending(path: "b.env"))
        let result = try FileScanner(rules: FileRules(text: "*.env")).scan([base.url])
        let parts = result.split(maxBytes: Presets.maxFileBytes)
        #expect(parts.kept.map(\.url.lastPathComponent) == ["a.env"])
        #expect(parts.tooLarge.map(\.url.lastPathComponent) == ["b.env"])
    }

    @Test("A watched folder that is gone stops the scan")
    func missingFolder() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let gone = base.url.appending(path: "gone", directoryHint: .isDirectory)
        #expect(throws: ScanError.missingFolder(gone.path(percentEncoded: false))) {
            try FileScanner(rules: FileRules(text: ".env")).scan([gone])
        }
    }

    @Test("A file named as a watched folder stops the scan")
    func fileAsFolder() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let file = base.url.appending(path: "notes.txt")
        try Data("x".utf8).write(to: file)
        #expect(throws: ScanError.missingFolder(file.path(percentEncoded: false))) {
            try FileScanner(rules: FileRules(text: ".env")).scan([file])
        }
    }

    @Test("The built-in links parse, and go where they should")
    func links() {
        #expect(Links.support.absoluteString == "https://envsurance.com/support")
        #expect(Links.newIssue.absoluteString == "https://github.com/envsurance/envsurance/issues/new")
        #expect(Links.checked("https://github.com/envsurance/envsurance").host() == "github.com")
    }
}
