// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FileRules.swift (envsurance)
import Foundation

/// The rules that decide which files are saved, read from text with one pattern per line.
///
/// A pattern matches file names (`*.pem`), or the end of the path when it holds a slash
/// (`supabase/.env`). A trailing `/` means a folder and everything inside it (`secrets/`).
/// A `!` in front means never save it, and a `!` rule always wins. Upper and lower case count as
/// the same. Blank lines and lines that start with `#` are left out.
public struct FileRules: Sendable, Hashable {
    /// Every rule, in the order of the text.
    public let rules: [FileRule]
    private let saveFiles: [FileRule]
    private let saveFolders: [FileRule]
    private let neverFiles: [FileRule]
    private let neverFolders: [FileRule]

    /// Reads the rules from their text.
    public init(text: String) {
        var parsed: [FileRule] = []
        for raw in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") {
                continue
            }
            var pattern = String(line.drop(while: { $0 == "!" })).trimmingCharacters(in: .whitespacesAndNewlines)
            let isFolder = pattern.hasSuffix("/")
            while pattern.hasPrefix("**/") {
                pattern.removeFirst(3)
            }
            pattern = pattern.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if pattern.isEmpty {
                continue
            }
            let depth = pattern.filter { $0 == "/" }.count + 1
            parsed.append(
                FileRule(
                    saves: !line.hasPrefix("!"),
                    isFolder: isFolder,
                    pattern: pattern.lowercased(),
                    depth: depth,
                    line: line
                )
            )
        }
        rules = parsed
        saveFiles = parsed.filter { $0.saves && !$0.isFolder }
        saveFolders = parsed.filter { $0.saves && $0.isFolder }
        neverFiles = parsed.filter { !$0.saves && !$0.isFolder }
        neverFolders = parsed.filter { !$0.saves && $0.isFolder }
    }

    /// Whether the scan stays out of a folder, given its path inside the watched folder in lower case.
    func skipsFolder(_ path: [String]) -> Bool {
        neverFolders.contains { $0.matches(path) }
    }

    /// Whether a folder, or one above it inside the watched folder, is saved whole. The path is in
    /// lower case, and empty for the watched folder itself.
    func savesEverything(in path: [String]) -> Bool {
        guard !path.isEmpty else {
            return false
        }
        return (1...path.count).contains { length in
            let above = Array(path.prefix(length))
            return saveFolders.contains { $0.matches(above) }
        }
    }

    /// Whether a file is saved, given its path inside the watched folder in lower case, and whether
    /// a folder above it is saved whole. A `!` rule always wins.
    func savesFile(_ path: [String], insideSavedFolder: Bool) -> Bool {
        guard insideSavedFolder || saveFiles.contains(where: { $0.matches(path) }) else {
            return false
        }
        return !neverFiles.contains { $0.matches(path) }
    }
}
