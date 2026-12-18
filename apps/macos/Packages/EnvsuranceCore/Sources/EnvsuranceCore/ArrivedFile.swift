// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/ArrivedFile.swift (envsurance)

/// A file backed up for the first time, in a group Envsurance already backs up.
public struct ArrivedFile: Sendable, Hashable {
    /// Its path inside the watched folder, as the notification shows it.
    public let path: String
    /// How the settings remember it.
    public let key: String

    /// A file that arrived at `path`.
    public init(path: String, key: String) {
        self.path = path
        self.key = key
    }
}
