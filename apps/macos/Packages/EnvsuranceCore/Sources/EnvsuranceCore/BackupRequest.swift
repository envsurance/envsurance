// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupRequest.swift (envsurance)
import Foundation

/// Everything one backup needs, with every folder already reached: the app opens the security scopes and
/// closes them once the backup has finished.
public struct BackupRequest: Sendable {
    /// The watched folders.
    public var roots: [WatchedRoot]
    /// What to back up.
    public var selection: Selection
    /// What the user left out.
    public var leftOut: [LeftOut]
    /// The user's home folder, which entry names start from. In the sandbox it is not the container's.
    public var home: URL
    /// The folder this Mac's snapshots go into. It is made when it is missing.
    public var snapshotFolder: URL
    /// The post-quantum public key snapshots are encrypted to.
    public var recipient: String
    /// The fingerprint of the last snapshot, when there is one: an unchanged set of files writes nothing.
    public var previousFingerprint: String?
    /// When the backup runs, which names the snapshot.
    public var date: Date
    /// The keys of the files backed up before (`FileGroup`), or nil at the first check.
    public var knownFiles: Set<String>?
    /// The keys of the groups Envsurance backs up (`FileGroup`), or nil at the first check, which takes every
    /// group it finds as known.
    public var knownGroups: Set<String>?
    /// The watched folders the checks before went through. A folder not among them is new, and its groups are
    /// taken as known.
    public var knownFolders: Set<PickedFolder.ID>?

    /// A request with every part given.
    public init(
        roots: [WatchedRoot],
        selection: Selection,
        leftOut: [LeftOut],
        home: URL,
        snapshotFolder: URL,
        recipient: String,
        previousFingerprint: String?,
        date: Date,
        knownFiles: Set<String>? = nil,
        knownGroups: Set<String>? = nil,
        knownFolders: Set<PickedFolder.ID>? = nil
    ) {
        self.roots = roots
        self.selection = selection
        self.leftOut = leftOut
        self.home = home
        self.snapshotFolder = snapshotFolder
        self.recipient = recipient
        self.previousFingerprint = previousFingerprint
        self.date = date
        self.knownFiles = knownFiles
        self.knownGroups = knownGroups
        self.knownFolders = knownFolders
    }
}
