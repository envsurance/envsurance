// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/SettingsError.swift (envsurance)

/// Why the settings could not be read or saved.
public enum SettingsError: Error, Sendable, Hashable {
    /// The file is there but is not settings this app can read. Holds what the reader said.
    case unreadable(String)
    /// The file comes from a later version of the app, which this one must not overwrite. Holds its version.
    case newerVersion(Int)
    /// The file could not be written. Holds what the system said.
    case notSaved(String)
}
