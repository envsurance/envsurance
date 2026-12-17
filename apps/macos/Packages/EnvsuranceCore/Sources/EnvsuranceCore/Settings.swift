// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Settings.swift (envsurance)

/// Everything the app keeps between launches, saved as one JSON file in its container by `SettingsStore`.
/// It holds settings only: the public half of the key, never the key, and no file's contents.
public struct Settings: Codable, Sendable, Hashable {
    /// The version of this layout. A file from a later version is never read or overwritten.
    public static let currentVersion = 1

    public var version: Int
    /// The folders the user watches.
    public var folders: [PickedFolder]
    /// What to back up.
    public var selection: Selection
    /// What the user unticked under Leave out.
    public var leftOut: [LeftOut]
    /// Where snapshots go, once chosen.
    public var destination: Destination?
    /// When snapshots are taken.
    public var schedule: Schedule
    /// The public half of the key, `age1pq1…`, once setup has confirmed the key. It can encrypt, not decrypt.
    public var recipient: String?
    /// Whether to post a notification when a backup fails.
    public var notifyOnFailure: Bool
    /// Whether setup finished: the key is confirmed and the first snapshot is saved.
    public var setupComplete: Bool
    /// The last snapshot saved.
    public var lastBackup: BackupRecord?

    /// The settings of an app that has not been set up.
    public init() {
        version = Settings.currentVersion
        folders = []
        selection = Selection()
        leftOut = []
        destination = nil
        schedule = Schedule()
        recipient = nil
        notifyOnFailure = false
        setupComplete = false
        lastBackup = nil
    }
}
