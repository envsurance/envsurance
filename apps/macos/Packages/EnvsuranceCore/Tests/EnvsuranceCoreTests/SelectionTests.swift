// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/SelectionTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The rules a selection makes, its counts, and the projects a scan finds.
@Suite("Selection and projects")
struct SelectionTests {
    @Test("The rules text holds the ticked groups, the user's patterns, then everything never saved")
    func rulesText() {
        let selection = Selection(presetIDs: ["keys", "env"], patterns: ["config.local.json"], skips: ["old/"])
        let lines = selection.rulesText.split(separator: "\n").map(String.init)
        let saves = lines.filter { !$0.hasPrefix("#") && !$0.hasPrefix("!") }
        #expect(saves == Presets.all[0].patterns + Presets.all[2].patterns + ["config.local.json"])
        #expect(lines.contains("!*.example"))
        #expect(lines.contains("!node_modules/"))
        #expect(lines.last == "!old/")
        #expect(selection.everything.presetIDs == Presets.all.map(\.id))
        #expect(selection.everything.patterns == selection.patterns)
        #expect(selection.everything.skips == selection.skips)
    }

    @Test("Typed patterns and skips are trimmed, and what cannot be one is refused")
    func cleaning() {
        #expect(Selection.cleaned(pattern: "  *.secret \n") == "*.secret")
        #expect(Selection.cleaned(pattern: "   ") == nil)
        #expect(Selection.cleaned(pattern: "# note") == nil)
        #expect(Selection.cleaned(pattern: "!*.pem") == nil)
        #expect(Selection.cleaned(skip: " !legacy/ ") == "legacy/")
        #expect(Selection.cleaned(skip: "!!") == nil)
    }

    @Test("Counts and the filter agree with a scan made with the same rules")
    func countsAndFilter() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write([
            "app/.env": "A=1", "app/.env.example": "A=", "app/key.pem": "k", "app/secrets/a.txt": "s",
            "app/node_modules/pkg/.env": "x", "app/notes.md": "n",
        ])
        let selection = Selection(presetIDs: ["env"], patterns: ["secrets/"])
        let everything = try FileScanner(rules: selection.everything.rules).scan([base.url])
        let direct = try FileScanner(rules: selection.rules).scan([base.url])
        let filtered = selection.filter(everything)
        #expect(paths(filtered) == paths(direct))
        #expect(paths(filtered) == ["app/.env", "app/secrets/a.txt"])
        #expect(selection.count(of: Presets.all[2].patterns, in: everything.files) == 1)
        #expect(selection.count(of: ["secrets/"], in: everything.files) == 1)
        #expect(selection.count(of: Presets.all[0].patterns, in: everything.files) == 1)
    }

    @Test("A folder with a .git folder or file is a project, each counted once")
    func projects() throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        try base.write(["a/.env": "1", "b/sub/.env": "2", "b/.git": "gitdir: elsewhere", "c/.env": "3"])
        try base.folder("a/.git/objects")
        try base.folder("a/vendor/d/.git")
        let rules = Selection(presetIDs: ["env"]).rules
        let scan = try FileScanner(rules: rules).scan([base.url])
        #expect(Set(scan.projects.map(\.components)) == [["a"], ["b"]])
        #expect(paths(scan) == ["a/.env", "b/sub/.env", "c/.env"])

        let inside = base.url.appending(path: "a", directoryHint: .isDirectory)
        let both = try FileScanner(rules: rules).scan([base.url, inside])
        #expect(both.projects.count == 2)

        let alone = try FileScanner(rules: rules).scan([inside])
        #expect(alone.projects.map(\.components) == [[]])
    }

    private func paths(_ scan: ScanResult) -> [String] {
        scan.files.map { $0.components.joined(separator: "/") }.sorted()
    }
}
