// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Selection.swift (envsurance)
import Foundation

/// What the user chose to back up: the groups they ticked, the patterns they added, and what they always
/// skip on top of the built-in list. It becomes the text of the file rules.
public struct Selection: Codable, Sendable, Hashable {
    /// The ids of the ticked groups, from `Presets.all`.
    public var presetIDs: [String]
    /// The user's own patterns, each saving what it matches.
    public var patterns: [String]
    /// What the user always skips on top of the built-in list: file patterns, and folders ending in `/`.
    public var skips: [String]

    /// A selection of these groups, patterns and skips.
    public init(presetIDs: [String] = [], patterns: [String] = [], skips: [String] = []) {
        self.presetIDs = presetIDs
        self.patterns = patterns
        self.skips = skips
    }

    /// The ticked groups, in the order setup shows them. An id that no group has is passed over.
    public var presets: [Preset] {
        Presets.all.filter { presetIDs.contains($0.id) }
    }

    /// The text of the rules: the ticked groups' patterns, the user's patterns, then what is never saved.
    public var rulesText: String {
        var lines = ["# What to save"]
        lines += presets.flatMap(\.patterns)
        lines += patterns
        lines.append("# Never saved")
        lines += Selection.neverLines(skips: skips)
        return lines.joined(separator: "\n") + "\n"
    }

    /// The rules this selection makes.
    public var rules: FileRules {
        FileRules(text: rulesText)
    }

    /// Every group ticked, with the same patterns and skips: the scan setup runs, so each group can show
    /// how many files it would save before the user decides.
    public var everything: Selection {
        Selection(presetIDs: Presets.all.map(\.id), patterns: patterns, skips: skips)
    }

    /// The files of `scan` that this selection saves. `scan` comes from a scan with these rules or with
    /// `everything`, whose rules save everything these do.
    public func filter(_ scan: ScanResult) -> ScanResult {
        let rules = self.rules
        var kept = scan
        kept.files = scan.files.filter { Selection.saves($0, by: rules) }
        return kept
    }

    /// How many of `files` a list of patterns saves on its own, with what is never saved left out: the count
    /// a group or a pattern of the user's shows in setup.
    public func count(of patterns: [String], in files: [FoundFile]) -> Int {
        let rules = FileRules(text: (patterns + Selection.neverLines(skips: skips)).joined(separator: "\n"))
        return files.filter { Selection.saves($0, by: rules) }.count
    }

    /// A pattern the user typed, ready to add: trimmed, or nil when it is empty, a comment, or a `!` rule,
    /// which belongs under what is always skipped.
    public static func cleaned(pattern: String) -> String? {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("#"), !trimmed.hasPrefix("!") else {
            return nil
        }
        return trimmed
    }

    /// A skip the user typed, ready to add: trimmed, without a `!` in front, or nil when nothing is left.
    public static func cleaned(skip: String) -> String? {
        let trimmed = String(skip.trimmingCharacters(in: .whitespacesAndNewlines).drop(while: { $0 == "!" }))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else {
            return nil
        }
        return trimmed
    }

    /// The `!` lines: the built-in templates and folders, then the user's skips.
    static func neverLines(skips: [String]) -> [String] {
        Presets.neverFiles.map { "!" + $0 } + Presets.neverFolders.map { "!" + $0 + "/" } + skips.map { "!" + $0 }
    }

    /// Whether `rules` save `file`, as the scanner decides it, given the file's path inside its watched folder.
    static func saves(_ file: FoundFile, by rules: FileRules) -> Bool {
        saves(path: file.components.map { $0.lowercased() }, by: rules)
    }

    /// Whether `rules` save the file at `path` inside its watched folder, in lower case, as the scanner
    /// decides it.
    static func saves(path: [String], by rules: FileRules) -> Bool {
        let folders = Array(path.dropLast())
        guard !isSkipped(folders, by: rules) else {
            return false
        }
        return rules.savesFile(path, insideSavedFolder: rules.savesEverything(in: folders))
    }

    /// Whether the scanner stays out of the folder at `path` inside its watched folder, in lower case: a `!`
    /// rule names it or a folder above it, at any depth.
    static func isSkipped(_ path: [String], by rules: FileRules) -> Bool {
        stride(from: 1, through: path.count, by: 1).contains { length in
            rules.skipsFolder(Array(path.prefix(length)))
        }
    }
}
