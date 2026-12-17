// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupOutcome.swift (envsurance)

/// How a backup ended when it did not fail.
public enum BackupOutcome: Sendable, Hashable {
    /// A snapshot was saved.
    case saved(BackupRecord, notes: BackupNotes)
    /// Nothing changed since the last snapshot, so none was written.
    case unchanged(files: Int, projects: Int, notes: BackupNotes)
}
