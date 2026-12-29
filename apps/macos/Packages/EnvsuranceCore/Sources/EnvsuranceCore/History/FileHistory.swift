// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/FileHistory.swift (envsurance)
import Foundation

/// Every version of one file that a Mac's backups hold, oldest first.
public struct FileHistory: Sendable, Hashable, Identifiable {
    /// The file's name in the backups: its path from the home folder.
    public let name: String
    /// Its versions, oldest first. Never empty, and no version is the same as the one before it.
    public let versions: [FileVersion]

    public var id: String {
        name
    }

    /// The file's own name, such as `.env.local`.
    public var fileName: String {
        name.split(separator: "/").last.map(String.init) ?? name
    }

    /// How many times it changed.
    public var changes: Int {
        versions.count - 1
    }

    /// Whether any version of it is text, so there are lines to read and to look through.
    public var hasLines: Bool {
        versions.contains { $0.lines != nil }
    }

    /// Where the file goes back to on a Mac whose home folder is `home`.
    public func location(home: URL) -> URL {
        EntryName.location(of: name, home: home)
    }

    /// The histories of the files in `backups`, given in any order. A backup that holds a file as the one before it
    /// did adds no version, and one that doesn't hold a file says nothing about it: the backup a restore saves first
    /// holds only the files it replaced. The file that changed last comes first; files that never changed follow, by
    /// name.
    public static func of(_ backups: [(snapshot: SnapshotFile, entries: [TarEntry])]) -> [FileHistory] {
        var versions: [String: [FileVersion]] = [:]
        let ordered = backups.sorted {
            $0.snapshot.date == $1.snapshot.date ? $0.snapshot.id < $1.snapshot.id : $0.snapshot.date < $1.snapshot.date
        }
        for backup in ordered {
            for entry in backup.entries where versions[entry.name]?.last?.entry.contents != entry.contents {
                versions[entry.name, default: []].append(FileVersion(snapshot: backup.snapshot, entry: entry))
            }
        }
        return versions.map { FileHistory(name: $0.key, versions: $0.value) }.sorted(by: isBefore)
    }

    /// Whether `first` comes before `second` in the list.
    private static func isBefore(_ first: FileHistory, _ second: FileHistory) -> Bool {
        let firstChange = first.changes > 0 ? first.versions.last?.snapshot.date : nil
        let secondChange = second.changes > 0 ? second.versions.last?.snapshot.date : nil
        switch (firstChange, secondChange) {
        case (let one?, let other?) where one != other:
            return one > other
        case (.some, nil):
            return true
        case (nil, .some):
            return false
        default:
            return first.name < second.name
        }
    }
}
