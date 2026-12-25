// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/HistoryVectors.swift (envsurance)
import Foundation

/// The shared test vectors of stashed copies and histories: shared/history/vectors.json, written by
/// shared/history/make-vectors.py from the reference implementation. The gate checks that the file is current.
struct HistoryVectors: Decodable {
    struct NameCase: Decodable {
        let name: String
        let number: Int
        let stashed: String
    }

    struct OriginalCase: Decodable {
        let name: String
        let original: String?
    }

    struct LineCase: Decodable {
        let line: String
        let hidden: String
    }

    struct TextCase: Decodable {
        let text: String
        let lines: [String]
    }

    struct ChangeCase: Decodable {
        let old: [String]
        let new: [String]
        let removed: Set<Int>
        let added: Set<Int>
    }

    struct HistoryCase: Decodable {
        struct Snapshot: Decodable {
            let date: Int
            let files: [String: String]
        }

        struct File: Decodable, Equatable {
            let name: String
            let versions: [Version]
        }

        struct Version: Decodable, Equatable {
            let date: Int
            let contents: String
        }

        let snapshots: [Snapshot]
        let files: [File]
    }

    let hidden: String
    let stashed: [NameCase]
    let originals: [OriginalCase]
    let lines: [LineCase]
    let texts: [TextCase]
    let changes: [ChangeCase]
    let histories: [HistoryCase]

    static func load() throws -> HistoryVectors {
        try JSONDecoder().decode(HistoryVectors.self, from: Data(contentsOf: TestPaths.historyVectors))
    }
}
