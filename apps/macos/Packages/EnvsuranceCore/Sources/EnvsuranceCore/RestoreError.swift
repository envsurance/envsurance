// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/RestoreError.swift (envsurance)

/// Why a restore failed. Paths are kept for the app's own message and are never written to a log.
public enum RestoreError: Error, Sendable, Hashable {
    /// The snapshot could not be copied into the app's own folder, the one place age may read it from. Holds
    /// what the system said.
    case notCopied(String)
    /// The snapshot opened, but what it holds is not an archive Envsurance can read.
    case damaged
    /// A file could not be written. Holds its path.
    case notWritten(String)
    /// The new folder for a restore could not be made. Holds the path of the folder it was to go in.
    case noNewFolder(String)
    /// A file could not be stashed before the restore replaced it, so the restore did not start. Holds its path.
    case notStashed(String)
    /// A stashed copy could not be removed. Holds its path.
    case notRemoved(String)
}
