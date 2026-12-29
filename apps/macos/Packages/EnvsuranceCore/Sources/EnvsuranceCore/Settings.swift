// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Settings.swift (envsurance)
import Foundation

/// Everything the app keeps between launches, saved as one JSON file in its container by `SettingsStore`.
/// It holds settings only: the public half of the key, never the key, no file's contents, and no path of a
/// file it backs up, which it remembers by key (`FileGroup`).
public struct Settings: Codable, Sendable, Hashable {
    /// The version of this layout. A file from a later version is never read or overwritten. Version 2 added
    /// everything from `lastCheck` on, and version 3 everything from `stashesReplacedFiles` on, `earlierKeys` and
    /// `loginItemIsHeld`; an earlier file reads with their starting values.
    public static let currentVersion = 3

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
    /// The keys the user has reset, oldest first. Each opens the snapshots of its time.
    public var earlierKeys: [EarlierKey]
    /// Whether the entry that opens Envsurance at login is another copy's, so only System Settings shows and changes it
    /// (`LoginItemReport`).
    public var loginItemIsHeld: Bool
    /// Whether to post a notification when a backup fails.
    public var notifyOnFailure: Bool
    /// Whether setup finished: the key is confirmed and the first snapshot is saved.
    public var setupComplete: Bool
    /// The last snapshot saved.
    public var lastBackup: BackupRecord?
    /// When the last check started: a backup, or a scan that found nothing changed.
    public var lastCheck: Date?
    /// The snapshots this Mac saved, oldest first, for Backups. The newest 500 are kept.
    public var history: [BackupRecord]
    /// The files Envsurance backed up, by key, or nil until the first check.
    public var knownFiles: Set<String>?
    /// The groups Envsurance backs up or the user decided on, by key, or nil until the first check, which takes
    /// every group it finds as known.
    public var knownGroups: Set<String>?
    /// The watched folders the checks went through, or nil until the first check. The groups of a folder added
    /// since are taken as known at the next check.
    public var knownFolders: Set<PickedFolder.ID>?
    /// Groups waiting for the user that a notification was posted for already.
    public var announcedGroups: Set<String>
    /// Whether to post a notification for new files and new projects.
    public var notifyAboutArrivals: Bool
    /// When the app last asked whether a restore was useful.
    public var supportAskedAt: Date?
    /// Whether the user said never to ask again.
    public var supportNeverAsk: Bool
    /// Whether a restore keeps a plain copy of each file it replaces until the user has checked the restore.
    public var stashesReplacedFiles: Bool
    /// The folder those copies go into, or nil when each stays beside its file.
    public var stashFolder: PickedFolder?
    /// The restores the user has not checked yet, oldest first.
    public var restoreChecks: [RestoreCheck]

    /// How many snapshots `history` keeps.
    public static let historyLimit = 500

    /// The settings of an app that has not been set up.
    public init() {
        version = Settings.currentVersion
        folders = []
        selection = Selection()
        leftOut = []
        destination = nil
        schedule = Schedule()
        recipient = nil
        earlierKeys = []
        loginItemIsHeld = false
        notifyOnFailure = false
        setupComplete = false
        lastBackup = nil
        lastCheck = nil
        history = []
        knownFiles = nil
        knownGroups = nil
        knownFolders = nil
        announcedGroups = []
        notifyAboutArrivals = true
        supportAskedAt = nil
        supportNeverAsk = false
        stashesReplacedFiles = true
        stashFolder = nil
        restoreChecks = []
    }

    /// Reads settings of this version or an earlier one. What an earlier version did not have starts at its
    /// starting value, and the settings are saved as this version from then on.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let start = Settings()
        version = Settings.currentVersion
        folders = try values.decode([PickedFolder].self, forKey: .folders)
        selection = try values.decode(Selection.self, forKey: .selection)
        leftOut = try values.decode([LeftOut].self, forKey: .leftOut)
        destination = try values.decodeIfPresent(Destination.self, forKey: .destination)
        schedule = try values.decode(Schedule.self, forKey: .schedule)
        recipient = try values.decodeIfPresent(String.self, forKey: .recipient)
        earlierKeys = try values.decodeIfPresent([EarlierKey].self, forKey: .earlierKeys) ?? start.earlierKeys
        loginItemIsHeld = try values.decodeIfPresent(Bool.self, forKey: .loginItemIsHeld) ?? start.loginItemIsHeld
        notifyOnFailure = try values.decode(Bool.self, forKey: .notifyOnFailure)
        setupComplete = try values.decode(Bool.self, forKey: .setupComplete)
        lastBackup = try values.decodeIfPresent(BackupRecord.self, forKey: .lastBackup)
        lastCheck = try values.decodeIfPresent(Date.self, forKey: .lastCheck)
        history = try values.decodeIfPresent([BackupRecord].self, forKey: .history) ?? start.history
        knownFiles = try values.decodeIfPresent(Set<String>.self, forKey: .knownFiles)
        knownGroups = try values.decodeIfPresent(Set<String>.self, forKey: .knownGroups)
        knownFolders = try values.decodeIfPresent(Set<PickedFolder.ID>.self, forKey: .knownFolders)
        announcedGroups = try values.decodeIfPresent(Set<String>.self, forKey: .announcedGroups)
            ?? start.announcedGroups
        notifyAboutArrivals = try values.decodeIfPresent(Bool.self, forKey: .notifyAboutArrivals)
            ?? start.notifyAboutArrivals
        supportAskedAt = try values.decodeIfPresent(Date.self, forKey: .supportAskedAt)
        supportNeverAsk = try values.decodeIfPresent(Bool.self, forKey: .supportNeverAsk) ?? start.supportNeverAsk
        stashesReplacedFiles = try values.decodeIfPresent(Bool.self, forKey: .stashesReplacedFiles)
            ?? start.stashesReplacedFiles
        stashFolder = try values.decodeIfPresent(PickedFolder.self, forKey: .stashFolder)
        restoreChecks = try values.decodeIfPresent([RestoreCheck].self, forKey: .restoreChecks) ?? start.restoreChecks
    }

    /// Takes a new key, by its public half, once `record`, the first snapshot encrypted to it, is saved. The key before
    /// it is remembered by name, for the snapshots it made, and the next snapshot is held against `record`.
    public mutating func takeKey(_ newRecipient: String, savedFirst record: BackupRecord) {
        if let recipient {
            let until = Date(timeIntervalSince1970: record.date.timeIntervalSince1970.rounded(.down))
            earlierKeys.append(EarlierKey(name: KeySlot.suggestedName(recipient: recipient), until: until))
        }
        recipient = newRecipient
        lastBackup = record
        remember(record)
    }

    /// The key that opens `snapshot` when it is not the one in use: this Mac saved it before the user reset that key.
    /// Nil for a snapshot the key in use opens, and for one this Mac doesn't remember saving, such as another Mac's.
    public func earlierKey(for snapshot: SnapshotFile) -> EarlierKey? {
        guard let record = record(of: snapshot) else {
            return nil
        }
        return earlierKeys.first { record.date < $0.until }
    }

    /// The name of the key that opens `snapshot`, for one this Mac remembers saving.
    public func keyName(for snapshot: SnapshotFile) -> String? {
        guard record(of: snapshot) != nil else {
            return nil
        }
        return earlierKey(for: snapshot)?.name ?? recipient.map { KeySlot.suggestedName(recipient: $0) }
    }

    /// What this Mac remembers of `snapshot`. A file in this Mac's folder alone proves nothing: a Mac of the same name
    /// may have used the folder before it, with a key of its own.
    private func record(of snapshot: SnapshotFile) -> BackupRecord? {
        guard snapshot.mac == destination?.macFolderName else {
            return nil
        }
        return history.last { $0.fileName == snapshot.fileName }
    }

    /// Adds a snapshot this Mac saved to `history`, keeping the newest `historyLimit`.
    public mutating func remember(_ record: BackupRecord) {
        history.append(record)
        if history.count > Settings.historyLimit {
            history.removeFirst(history.count - Settings.historyLimit)
        }
    }
}
