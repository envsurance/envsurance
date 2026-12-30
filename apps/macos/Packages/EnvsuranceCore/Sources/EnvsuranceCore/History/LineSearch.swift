// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/LineSearch.swift (envsurance)
import Foundation

/// Finds the lines of a file that hold what the user looks for: the name of a variable, or a part of a value. It reads
/// the lines as they are, so a value is found while it is hidden on the page.
public struct LineSearch: Sendable, Hashable {
    /// What the user looks for, without the spaces around it. Empty when they look for nothing.
    public let wanted: String

    /// A search for what the user typed or pasted.
    public init(_ typed: String = "") {
        wanted = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether there is something to look for. Without it, every line is found.
    public var isActive: Bool {
        !wanted.isEmpty
    }

    /// Whether `line` holds it, in capitals or not.
    public func finds(_ line: String) -> Bool {
        !isActive || line.range(of: wanted, options: .caseInsensitive) != nil
    }

    /// The places in `lines` of the ones that hold it.
    public func places(in lines: [String]) -> [Int] {
        lines.indices.filter { finds(lines[$0]) }
    }

    /// What it finds in the history of a file.
    public struct Finding: Sendable, Hashable {
        /// The changes that touched it, each by the place of the version before it: a line that holds it came, went or
        /// says something else.
        public let changes: [Int]
        /// Whether any version holds it.
        public let isThere: Bool
    }

    /// Looks through every version of `file`. Without something to look for, every change is found.
    public func look(through file: FileHistory) -> Finding {
        guard isActive else {
            return Finding(changes: Array(0..<file.changes), isThere: true)
        }
        // Versions share most of their lines, and each line is looked at once.
        var known: [String: Bool] = [:]
        let found = file.versions.map { version in
            (version.lines ?? []).filter { line in
                if let answer = known[line] {
                    return answer
                }
                let answer = finds(line)
                known[line] = answer
                return answer
            }
        }
        return Finding(
            changes: (0..<file.changes).filter { found[$0] != found[$0 + 1] },
            isThere: found.contains { !$0.isEmpty }
        )
    }

    /// The ones among `files` that hold a change that touched it. Without something to look for, every file that ever
    /// changed.
    public func touched(among files: [FileHistory]) -> Set<FileHistory.ID> {
        Set(files.lazy.filter { !look(through: $0).changes.isEmpty }.map(\.id))
    }
}
