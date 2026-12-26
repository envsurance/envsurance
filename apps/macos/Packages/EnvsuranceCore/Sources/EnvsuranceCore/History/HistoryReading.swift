// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/HistoryReading.swift (envsurance)

/// What came of reading a Mac's backups: its files' histories, and how many backups did not open.
public struct HistoryReading: Sendable, Hashable {
    /// Every file's history, the one that changed last first.
    public let files: [FileHistory]
    /// How many backups opened.
    public let opened: Int
    /// How many backups another key made, so this one doesn't open them.
    public let withOtherKey: Int
    /// How many backups could not be read.
    public let unreadable: Int
}
