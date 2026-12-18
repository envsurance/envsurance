// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupRecord.swift (envsurance)
import Foundation

/// The last snapshot saved: what the menu shows, and what tells the next backup whether anything changed.
public struct BackupRecord: Codable, Sendable, Hashable {
    /// When it was taken.
    public var date: Date
    /// Its file name, such as `env-2026-12-17_09-30-00.tar.gz.age`.
    public var fileName: String
    /// How many files it holds.
    public var files: Int
    /// How many projects those files come from.
    public var projects: Int
    /// The fingerprint of its contents (`Fingerprint`), with no file name, date or byte of any file in it.
    public var fingerprint: String
    /// True for the snapshot a restore saves of the files it is about to replace, so it can be undone.
    /// Missing, which is false, in a record from before restores existed.
    public var isBeforeRestore: Bool?

    /// A record of one snapshot.
    public init(
        date: Date,
        fileName: String,
        files: Int,
        projects: Int,
        fingerprint: String,
        isBeforeRestore: Bool? = nil
    ) {
        self.date = date
        self.fileName = fileName
        self.files = files
        self.projects = projects
        self.fingerprint = fingerprint
        self.isBeforeRestore = isBeforeRestore
    }
}
