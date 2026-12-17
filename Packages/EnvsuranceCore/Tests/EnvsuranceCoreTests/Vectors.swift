// Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/Vectors.swift (envsurance)
import Foundation

/// The shared test vectors: Fixtures/vectors.json, written by scripts/make-vectors.py from the
/// reference implementation. The gate checks that the file is current.
struct Vectors: Decodable {
    struct GlobCase: Decodable {
        let pattern: String
        let text: String
        let match: Bool
    }

    struct ParsedRule: Decodable, Equatable {
        let saves: Bool
        let folder: Bool
        let pattern: String
        let depth: Int
    }

    struct RulesCase: Decodable {
        let text: String
        let parsed: [ParsedRule]
    }

    struct ScanCase: Decodable {
        let name: String
        let rules: String
        let roots: [String]
        let dirs: [String]
        let files: [String: Int]
        let links: [String: String]
        let selected: [String]
    }

    struct PresetCase: Decodable {
        let id: String
        let title: String
        let patterns: [String]
    }

    let globs: [GlobCase]
    let rules: [RulesCase]
    let scans: [ScanCase]
    let presets: [PresetCase]
    let neverFiles: [String]
    let neverFolders: [String]
    let maxFileBytes: Int

    struct MissingFixture: Error {}

    static func load() throws -> Vectors {
        guard let url = Bundle.module.url(forResource: "vectors", withExtension: "json", subdirectory: "Fixtures") else {
            throw MissingFixture()
        }
        return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }
}
