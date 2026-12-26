// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Stash/RestoreCheck.swift (envsurance)
import Foundation

/// A restore the user has not checked yet: whether it brought back the files they wanted. The copies of what it
/// replaced stay until they say so.
public struct RestoreCheck: Codable, Sendable, Hashable, Identifiable {
    public let id: UUID
    /// When the restore ran.
    public var restored: Date
    /// When the backup it restored from was saved.
    public var backup: Date
    /// Where the copies are: in this folder, or beside their files when nil.
    public var folder: StashFolder?
    /// The copies, one for each file the restore replaced.
    public var copies: [StashedCopy]

    /// A check of the restore that ran at `restored`.
    public init(id: UUID = UUID(), restored: Date, backup: Date, folder: StashFolder?, copies: [StashedCopy]) {
        self.id = id
        self.restored = restored
        self.backup = backup
        self.folder = folder
        self.copies = copies
    }
}
