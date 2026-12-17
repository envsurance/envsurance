// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Glob.swift (envsurance)

/// A shell pattern, matched against a whole string the way Python's `fnmatch.fnmatchcase` matches.
///
/// `*` matches any run of characters, slashes included. `?` matches one character. `[abc]`, `[a-z]`
/// and `[!abc]` match one character from a set, or one outside it. Every other character matches
/// itself. A `[` with no closing `]` is an ordinary character. Matching is case sensitive: callers
/// lower the case of both sides first.
public struct Glob: Sendable, Hashable {
    /// The pattern as given.
    public let pattern: String
    private let tokens: [Token]

    /// Compiles a pattern.
    public init(_ pattern: String) {
        self.pattern = pattern
        self.tokens = Glob.compile(Array(pattern.unicodeScalars))
    }

    /// Whether the whole of `text` matches the pattern.
    public func matches(_ text: String) -> Bool {
        let scalars = Array(text.unicodeScalars)
        var tokenIndex = 0
        var scalarIndex = 0
        var lastRunToken: Int?
        var lastRunStart = 0
        while scalarIndex < scalars.count {
            if tokenIndex < tokens.count, tokens[tokenIndex] == .anyRun {
                lastRunToken = tokenIndex
                lastRunStart = scalarIndex
                tokenIndex += 1
            } else if tokenIndex < tokens.count, tokens[tokenIndex].accepts(scalars[scalarIndex]) {
                tokenIndex += 1
                scalarIndex += 1
            } else if let runToken = lastRunToken {
                // Let the last `*` take one more character and try again from there.
                lastRunStart += 1
                scalarIndex = lastRunStart
                tokenIndex = runToken + 1
            } else {
                return false
            }
        }
        while tokenIndex < tokens.count, tokens[tokenIndex] == .anyRun {
            tokenIndex += 1
        }
        return tokenIndex == tokens.count
    }

    private enum Token: Sendable, Hashable {
        case scalar(Unicode.Scalar)
        case anyOne
        case anyRun
        case set(negated: Bool, members: [Member])

        func accepts(_ candidate: Unicode.Scalar) -> Bool {
            switch self {
            case .scalar(let expected):
                return candidate == expected
            case .anyOne:
                return true
            case .anyRun:
                return false
            case .set(let negated, let members):
                return members.contains { $0.contains(candidate) } != negated
            }
        }
    }

    private enum Member: Sendable, Hashable {
        case scalar(Unicode.Scalar)
        case range(Unicode.Scalar, Unicode.Scalar)

        func contains(_ candidate: Unicode.Scalar) -> Bool {
            switch self {
            case .scalar(let member):
                return candidate == member
            case .range(let low, let high):
                return low <= candidate && candidate <= high
            }
        }
    }

    private struct Bracket {
        let token: Token
        let next: Int
    }

    private static func compile(_ pattern: [Unicode.Scalar]) -> [Token] {
        var tokens: [Token] = []
        var index = 0
        while index < pattern.count {
            let character = pattern[index]
            index += 1
            switch character {
            case "*":
                if tokens.last != .anyRun {
                    tokens.append(.anyRun)
                }
            case "?":
                tokens.append(.anyOne)
            case "[":
                if let bracket = bracket(in: pattern, from: index) {
                    tokens.append(bracket.token)
                    index = bracket.next
                } else {
                    tokens.append(.scalar(character))
                }
            default:
                tokens.append(.scalar(character))
            }
        }
        return tokens
    }

    /// The set that starts right after a `[`, at `start`, or nil when that bracket never closes.
    /// A `]` straight after the `[` or the `[!` belongs to the set. A `-` between two characters
    /// makes a range, and a `-` at either end stands for itself. A range that runs backwards
    /// matches nothing.
    private static func bracket(in pattern: [Unicode.Scalar], from start: Int) -> Bracket? {
        var end = start
        if end < pattern.count, pattern[end] == "!" {
            end += 1
        }
        if end < pattern.count, pattern[end] == "]" {
            end += 1
        }
        while end < pattern.count, pattern[end] != "]" {
            end += 1
        }
        guard end < pattern.count else {
            return nil
        }
        var body = Array(pattern[start..<end])
        let negated = body.first == "!"
        if negated {
            body.removeFirst()
        }
        var members: [Member] = []
        var index = 0
        while index < body.count {
            if index + 2 < body.count, body[index + 1] == "-" {
                let low = body[index]
                let high = body[index + 2]
                if low <= high {
                    members.append(.range(low, high))
                }
                index += 3
            } else {
                members.append(.scalar(body[index]))
                index += 1
            }
        }
        return Bracket(token: .set(negated: negated, members: members), next: end + 1)
    }
}
