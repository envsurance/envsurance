// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/ScanError.swift (envsurance)

/// Why a scan could not start.
public enum ScanError: Error, Sendable, Hashable {
    /// A watched folder is gone, or is not a folder. Holds its path.
    case missingFolder(String)
    /// A watched folder is there but cannot be read, usually because macOS has not granted access.
    /// Holds its path.
    case unreadableFolder(String)
}
