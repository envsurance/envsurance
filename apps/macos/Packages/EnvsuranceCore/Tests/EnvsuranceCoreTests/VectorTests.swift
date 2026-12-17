// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/VectorTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The Swift code against the reference implementation's answers, case by case.
@Suite("Shared test vectors")
struct VectorTests {
    @Test("Patterns match exactly where Python's fnmatch does")
    func globs() throws {
        let vectors = try Vectors.load()
        #expect(!vectors.globs.isEmpty)
        for item in vectors.globs {
            #expect(
                Glob(item.pattern).matches(item.text) == item.match,
                "pattern \(item.pattern) against \(item.text)"
            )
        }
    }

    @Test("Rules read the same as in the prototype")
    func rules() throws {
        let vectors = try Vectors.load()
        #expect(!vectors.rules.isEmpty)
        for item in vectors.rules {
            let parsed = FileRules(text: item.text).rules.map {
                Vectors.ParsedRule(saves: $0.saves, folder: $0.isFolder, pattern: $0.pattern, depth: $0.depth)
            }
            #expect(parsed == item.parsed, "rules text \(item.text)")
        }
    }

    @Test("Scans select the same files as the prototype")
    func scans() throws {
        let vectors = try Vectors.load()
        #expect(!vectors.scans.isEmpty)
        for item in vectors.scans {
            let base = try TemporaryFolder()
            defer { base.remove() }
            for dir in item.dirs {
                try FileManager.default.createDirectory(
                    at: base.url.appending(path: dir, directoryHint: .isDirectory),
                    withIntermediateDirectories: true
                )
            }
            for (path, size) in item.files {
                let url = base.url.appending(path: path, directoryHint: .notDirectory)
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try Data(repeating: 0x78, count: size).write(to: url)
            }
            for (path, target) in item.links {
                let url = base.url.appending(path: path, directoryHint: .notDirectory)
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try FileManager.default.createSymbolicLink(
                    atPath: url.path(percentEncoded: false),
                    withDestinationPath: target
                )
            }
            var roots: [URL: String] = [:]
            for root in item.roots {
                let url = root.isEmpty ? base.url : base.url.appending(path: root, directoryHint: .isDirectory)
                roots[url] = root
            }
            let ordered = item.roots.map { root in
                root.isEmpty ? base.url : base.url.appending(path: root, directoryHint: .isDirectory)
            }
            let result = try FileScanner(rules: FileRules(text: item.rules)).scan(ordered)
            let selected = result.files.map { file -> String in
                let prefix = roots[file.root] ?? "?"
                let inside = file.components.joined(separator: "/")
                return prefix.isEmpty ? inside : prefix + "/" + inside
            }
            #expect(selected.sorted() == item.selected, "scan \(item.name)")
        }
    }

    @Test("The presets and the lists of what is never saved match the prototype")
    func presets() throws {
        let vectors = try Vectors.load()
        #expect(Presets.all.map(\.id) == vectors.presets.map(\.id))
        #expect(Presets.all.map(\.title) == vectors.presets.map(\.title))
        #expect(Presets.all.map(\.patterns) == vectors.presets.map(\.patterns))
        #expect(Presets.neverFiles == vectors.neverFiles)
        #expect(Presets.neverFolders == vectors.neverFolders)
        #expect(Presets.maxFileBytes == vectors.maxFileBytes)
    }
}
