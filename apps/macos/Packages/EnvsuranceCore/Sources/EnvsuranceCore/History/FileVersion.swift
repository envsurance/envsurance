// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/FileVersion.swift (envsurance)
import Foundation

/// One version of a file: what it held, and the first backup that holds it.
public struct FileVersion: Sendable, Hashable, Identifiable {
    /// The first backup that holds this version.
    public let snapshot: SnapshotFile
    /// The file as that backup holds it.
    public let entry: TarEntry
    /// Its lines, or nil when it is not text.
    public let lines: [String]?

    /// The version `snapshot` holds.
    init(snapshot: SnapshotFile, entry: TarEntry) {
        self.snapshot = snapshot
        self.entry = entry
        lines = TextLines.of(entry.contents)
    }

    /// A backup holds one version of a file, so the backup tells versions apart.
    public var id: SnapshotFile.ID {
        snapshot.id
    }
}
