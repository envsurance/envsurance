// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupNotes.swift (envsurance)

/// What a backup passed over without failing, and what it found that is new.
public struct BackupNotes: Sendable, Hashable {
    /// Files larger than `Presets.maxFileBytes`, left out of the snapshot.
    public let tooLarge: Int
    /// Files and folders that could not be read.
    public let unreadable: Int
    /// Files backed up for the first time, and groups found for the first time that wait for the user.
    public let arrivals: Arrivals

    /// Notes with these counts and arrivals.
    public init(tooLarge: Int, unreadable: Int, arrivals: Arrivals = Arrivals()) {
        self.tooLarge = tooLarge
        self.unreadable = unreadable
        self.arrivals = arrivals
    }
}
