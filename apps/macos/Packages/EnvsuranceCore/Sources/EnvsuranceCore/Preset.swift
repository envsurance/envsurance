// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Preset.swift (envsurance)

/// A group of file patterns that setup offers as one choice, such as ".env files".
public struct Preset: Sendable, Hashable, Identifiable {
    /// A short stable name, such as `env`.
    public let id: String
    /// What setup shows.
    public let title: String
    /// The patterns it adds to the rules.
    public let patterns: [String]
}
