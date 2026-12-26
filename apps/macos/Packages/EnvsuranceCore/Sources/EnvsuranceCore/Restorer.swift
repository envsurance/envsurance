// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Restorer.swift (envsurance)
import Foundation

/// Writes files from an opened snapshot back to the Mac: in their old places, or into a new folder. Each file is
/// written to a private temporary file beside its place first, with its own permissions from the start, and then
/// takes the place in one step, so no reader ever sees half a file or a file open to others.
public enum Restorer {
    /// Puts `items` back where they were, replacing what is there now, with each file's permissions and time.
    /// Folders that are missing are made. Returns how many files were written.
    @discardableResult
    public static func putBack(_ items: [RestoreItem]) throws -> Int {
        for item in items {
            try write(item.entry, to: item.location)
        }
        return items.count
    }

    /// Copies `entries` into a new folder inside `parent`, named after `date`, each under its name in the
    /// snapshot, and returns that folder. Nothing on the Mac is replaced.
    public static func copy(_ entries: [TarEntry], into parent: URL, date: Date) throws -> URL {
        let folder = try newFolder(in: parent, date: date)
        for entry in entries {
            try write(entry, to: folder.appending(path: entry.name, directoryHint: .notDirectory))
        }
        return folder
    }

    /// A new folder, named with `start` and the date and readable by this user only. A second one in the same second
    /// gets a number after the name.
    static func newFolder(in parent: URL, named start: String = "Envsurance restore", date: Date) throws -> URL {
        let manager = FileManager.default
        let base = start + " " + SnapshotName.stamp(for: date, timeZone: .current)
        for number in 1...100 {
            let name = number == 1 ? base : "\(base) \(number)"
            let folder = parent.appending(path: name, directoryHint: .isDirectory)
            guard !manager.fileExists(atPath: folder.path(percentEncoded: false)) else {
                continue
            }
            do {
                try manager.createDirectory(at: folder, withIntermediateDirectories: false,
                                            attributes: [.posixPermissions: 0o700])
                return folder
            } catch {
                throw RestoreError.noNewFolder(parent.path(percentEncoded: false))
            }
        }
        throw RestoreError.noNewFolder(parent.path(percentEncoded: false))
    }

    /// Writes one file: a private temporary file beside `target`, which then takes `target`'s place.
    static func write(_ entry: TarEntry, to target: URL) throws {
        let manager = FileManager.default
        let folder = target.deletingLastPathComponent()
        let temporary = folder.appending(
            path: ".envsurance-\(UUID().uuidString).restoring",
            directoryHint: .notDirectory
        )
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw RestoreError.notWritten(target.path(percentEncoded: false))
        }
        guard manager.createFile(
            atPath: temporary.path(percentEncoded: false),
            contents: entry.contents,
            attributes: [.posixPermissions: entry.mode & 0o777]
        ) else {
            throw RestoreError.notWritten(target.path(percentEncoded: false))
        }
        do {
            if manager.fileExists(atPath: target.path(percentEncoded: false)) {
                // The new file's metadata, so its private permissions are not traded for the old file's.
                _ = try manager.replaceItemAt(
                    target,
                    withItemAt: temporary,
                    backupItemName: nil,
                    options: [.usingNewMetadataOnly]
                )
            } else {
                try manager.moveItem(at: temporary, to: target)
            }
        } catch {
            // The file did not take its place. The temporary copy holds the file's contents, so it goes; a
            // failure to remove it leaves a hidden file the user can see in Finder with hidden files shown.
            try? manager.removeItem(at: temporary)
            throw RestoreError.notWritten(target.path(percentEncoded: false))
        }
        // The time only tells the file's age. A failure to set it leaves the file in place with today's time.
        try? manager.setAttributes(
            [.modificationDate: entry.modified],
            ofItemAtPath: target.path(percentEncoded: false)
        )
    }
}
