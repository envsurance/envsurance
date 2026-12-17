// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupNotes.swift (envsurance)

/// What a backup passed over without failing.
public struct BackupNotes: Sendable, Hashable {
    /// Files larger than `Presets.maxFileBytes`, left out of the snapshot.
    public let tooLarge: Int
    /// Files and folders that could not be read.
    public let unreadable: Int

    /// Notes with these counts.
    public init(tooLarge: Int, unreadable: Int) {
        self.tooLarge = tooLarge
        self.unreadable = unreadable
    }
}
