// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupError.swift (envsurance)

/// Why a backup failed. Paths are kept for the app's own message and are never written to a log.
public enum BackupError: Error, Sendable, Hashable {
    /// No folder is watched.
    case noFolders
    /// A watched folder is gone. Holds its path.
    case missingFolder(String)
    /// A watched folder cannot be read. Holds its path.
    case unreadableFolder(String)
    /// The selection saves no file in the watched folders, or the user left out every one.
    case nothingToBackUp
    /// The snapshot folder could not be made or written. Holds its path.
    case snapshotFolderNotWritable(String)
    /// A snapshot of the same second is already there. Holds its name.
    case snapshotExists(String)
    /// Compressing the archive failed.
    case compressionFailed
    /// Encrypting failed.
    case encryption(AgeError)
    /// The file age wrote does not carry exactly one post-quantum stanza, so it was not kept.
    case notPostQuantum
    /// The snapshot could not be written. Holds what the system said.
    case notSaved(String)
    /// The current version of a file a restore would replace could not be saved. Holds its path.
    case notSavedFirst(String)
}
