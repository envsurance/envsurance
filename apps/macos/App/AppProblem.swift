// apps/macos/App/AppProblem.swift (envsurance)

/// Why something the app does around a backup failed, before the backup itself runs.
nonisolated enum AppProblem: Error {
    /// Setup has not chosen where backups go.
    case noDestination
    /// Setup has not confirmed a key.
    case noKey
    /// A backup is running, so the key can't change now.
    case backupRunning
    /// A folder's bookmark no longer finds it. Holds the path it had.
    case folderGone(String)
    /// macOS refused a bookmark for a folder the user picked. Holds its path.
    case folderNotKept(String)
    /// The policy PDF could not be written.
    case policyNotSaved
    /// No copy a restore stashed is where it was.
    case copiesGone
}
