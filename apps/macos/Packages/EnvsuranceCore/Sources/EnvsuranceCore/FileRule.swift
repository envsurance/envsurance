// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/FileRule.swift (envsurance)

/// One line of the file rules: a pattern, what it names, and whether it saves or never saves.
public struct FileRule: Sendable, Hashable {
    /// True for a rule that saves. False for a `!` rule, which never saves and always wins.
    public let saves: Bool
    /// True when the line ended in `/`: the rule names folders and covers everything inside them.
    public let isFolder: Bool
    /// The pattern in lower case, without the `!`, a leading `**/` or the slashes at either end.
    public let pattern: String
    /// How many names at the end of a path the pattern is matched against.
    public let depth: Int
    /// The line as written, without the blanks around it.
    public let line: String
    private let glob: Glob

    init(saves: Bool, isFolder: Bool, pattern: String, depth: Int, line: String) {
        self.saves = saves
        self.isFolder = isFolder
        self.pattern = pattern
        self.depth = depth
        self.line = line
        self.glob = Glob(pattern)
    }

    /// Whether the rule matches the end of a path, given as names in lower case.
    func matches(_ names: [String]) -> Bool {
        guard names.count >= depth else {
            return false
        }
        return glob.matches(names.suffix(depth).joined(separator: "/"))
    }
}
