// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Stash/Stash.swift (envsurance)
import Foundation

/// The plain copies a restore keeps of the files it replaces, until the user has checked that it brought back the
/// right ones. They are made before anything is replaced, found again after a relaunch, and in the end removed or
/// put back. A copy is as readable as the file it was made of was: it is not encrypted, and no backup takes it
/// (`Presets.neverFiles`).
public enum Stash {
    /// Where a restore keeps its copies.
    public enum Place: Sendable, Hashable {
        /// Each beside its file, named by `StashName`.
        case besideFiles
        /// In a new folder in one the user picked, now at `url`, each under its file's path from the home folder.
        case folder(PickedFolder, url: URL)
    }

    /// A copy that is there.
    public struct Copy: Sendable, Hashable {
        /// Where it is.
        public let url: URL
        /// Where the file it was made of is.
        public let original: URL
        /// That file's permissions.
        public let mode: Int
    }

    /// The copies of one restore, and what the settings remember of them.
    public struct Made: Sendable, Hashable {
        public let check: RestoreCheck
        public let copies: [Copy]
    }

    /// What the name of a folder of copies starts with.
    static let folderStart = "Envsurance stash"
    /// What the keys of copies start with, apart from the keys of files and groups.
    private static let keyKind = "stash"

    // MARK: Making

    /// Copies `files` as they are now, before the restore of the backup saved at `backup` replaces them. Either
    /// every file is copied or none is: a copy that fails takes the ones before it with it, and throws.
    public static func make(
        of files: [URL],
        in place: Place,
        roots: [WatchedRoot],
        home: URL,
        backup: Date,
        date: Date
    ) throws -> Made {
        var folder: StashFolder?
        var base: URL?
        if case .folder(let picked, let url) = place {
            let made = try Restorer.newFolder(in: url, named: folderStart, date: date)
            folder = StashFolder(picked: picked, name: made.lastPathComponent)
            base = made
        }
        var copies: [Copy] = []
        var remembered: [StashedCopy] = []
        do {
            for file in files {
                let copy = try stash(file, in: base, home: home)
                copies.append(copy)
                guard let key = key(of: copy.url, base: base, folder: folder, roots: roots) else {
                    throw RestoreError.notStashed(file.path(percentEncoded: false))
                }
                remembered.append(StashedCopy(place: key, mode: copy.mode))
            }
        } catch {
            // Nothing was replaced yet, so the copies made so far hold nothing the files don't. One that can't be
            // removed is a file the user sees beside its original.
            try? remove(copies, base: base)
            throw error
        }
        let check = RestoreCheck(restored: date, backup: backup, folder: folder, copies: remembered)
        return Made(check: check, copies: copies)
    }

    /// Copies one file, readable by the user alone and with the file's own time.
    private static func stash(_ file: URL, in base: URL?, home: URL) throws -> Copy {
        let manager = FileManager.default
        let path = file.path(percentEncoded: false)
        guard let contents = manager.contents(atPath: path) else {
            throw RestoreError.notStashed(path)
        }
        // Permissions and a time that cannot be read fall back to private and now; the contents are what counts.
        let attributes = (try? manager.attributesOfItem(atPath: path)) ?? [:]
        let mode = (attributes[.posixPermissions] as? Int ?? 0o600) & 0o777
        let modified = attributes[.modificationDate] as? Date ?? Date()
        let target: URL
        if let base {
            let name = StashName.make(for: EntryName.make(for: file, home: home))
            target = base.appending(path: name, directoryHint: .notDirectory)
        } else {
            target = try freePlace(beside: file)
        }
        let entry = TarEntry(name: target.lastPathComponent, mode: 0o600, modified: modified, contents: contents)
        do {
            try Restorer.write(entry, to: target)
        } catch {
            throw RestoreError.notStashed(path)
        }
        return Copy(url: target, original: file, mode: mode)
    }

    /// The first place beside `file` that no earlier copy takes.
    private static func freePlace(beside file: URL) throws -> URL {
        let folder = file.deletingLastPathComponent()
        for number in 1...StashName.mostCopies {
            let name = StashName.make(for: file.lastPathComponent, number: number)
            let place = folder.appending(path: name, directoryHint: .notDirectory)
            if !FileManager.default.fileExists(atPath: place.path(percentEncoded: false)) {
                return place
            }
        }
        throw RestoreError.notStashed(file.path(percentEncoded: false))
    }

    /// How the settings remember the copy at `url`: by its place in the folder of copies, or in the watched folder
    /// it is in. Nil when it is in neither.
    private static func key(of url: URL, base: URL?, folder: StashFolder?, roots: [WatchedRoot]) -> String? {
        if let base, let folder {
            let root = WatchedRoot(id: folder.picked.id, url: base)
            return root.components(of: url).map { key(in: folder.picked.id, at: [folder.name] + $0) }
        }
        for root in roots {
            if let components = root.components(of: url) {
                return key(in: root.id, at: components)
            }
        }
        return nil
    }

    private static func key(in folderID: PickedFolder.ID, at components: [String]) -> String {
        FileGroup.key(kind: keyKind, folderID: folderID, path: components)
    }

    // MARK: Finding

    /// The copies of `check` that are still there. They are looked for by name in the watched folders `roots`, or
    /// in the folder made for them, inside `picked`, and known by the SHA-256 of their places. A copy the user moved
    /// or deleted is not among them. In this package an `async` function leaves the caller's actor, so a look
    /// through large folders never holds up the app.
    public static func find(
        _ check: RestoreCheck,
        roots: [WatchedRoot],
        picked: URL?,
        home: URL
    ) async throws -> [Copy] {
        let modes = Dictionary(check.copies.map { ($0.place, $0.mode) }, uniquingKeysWith: { first, _ in first })
        if let folder = check.folder {
            guard let picked else {
                return []
            }
            let base = picked.appending(path: folder.name, directoryHint: .isDirectory)
            return try files(in: base).compactMap { file in
                guard
                    let mode = modes[key(in: folder.picked.id, at: [folder.name] + file.components)],
                    let original = StashName.original(of: file.components.last ?? "")
                else {
                    return nil
                }
                let name = (file.components.dropLast() + [original]).joined(separator: "/")
                return Copy(url: file.url, original: EntryName.location(of: name, home: home), mode: mode)
            }
        }
        var found: [Copy] = []
        for root in roots {
            for file in try files(in: root.url) {
                guard
                    let mode = modes[key(in: root.id, at: file.components)],
                    let original = StashName.original(of: file.url.lastPathComponent),
                    !found.contains(where: { $0.url == file.url })
                else {
                    continue
                }
                let place = file.url.deletingLastPathComponent().appending(path: original, directoryHint: .notDirectory)
                found.append(Copy(url: file.url, original: place, mode: mode))
            }
        }
        return found
    }

    /// Every file in `folder` with a copy's name. A folder that is gone holds none.
    private static func files(in folder: URL) throws -> [FoundFile] {
        let rules = FileRules(text: "*\(StashName.suffix)\n*\(StashName.suffix)-*\n!node_modules/\n!.git/\n")
        do {
            return try FileScanner(rules: rules).scan([folder]).files
        } catch ScanError.missingFolder(_) {
            return []
        }
    }

    // MARK: Ending

    /// Removes `copies`, once the user has said the restore is right, and the folder made for them, now at `base`,
    /// unless the user put something else in it. A copy that is gone already counts as removed.
    public static func remove(_ copies: [Copy], base: URL?) throws {
        let manager = FileManager.default
        for copy in copies {
            let path = copy.url.path(percentEncoded: false)
            guard manager.fileExists(atPath: path) else {
                continue
            }
            do {
                try manager.removeItem(at: copy.url)
            } catch {
                throw RestoreError.notRemoved(path)
            }
        }
        guard let base, let left = manager.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return
        }
        for case let item as URL in left where item.lastPathComponent != ".DS_Store" {
            // An item whose kind cannot be read counts as one of the user's, and the folder stays.
            if (try? item.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile != false {
                return
            }
        }
        // Only empty folders are left. A folder that can't be removed changes nothing for the user's files.
        try? manager.removeItem(at: base)
    }

    /// Puts `copies` back in place of what the restore brought, with their files' own permissions and time, and
    /// removes them.
    public static func putBack(_ copies: [Copy], base: URL?) throws {
        let manager = FileManager.default
        for copy in copies {
            let path = copy.url.path(percentEncoded: false)
            guard let contents = manager.contents(atPath: path) else {
                throw RestoreError.notWritten(copy.original.path(percentEncoded: false))
            }
            // A time that cannot be read falls back to now.
            let attributes = (try? manager.attributesOfItem(atPath: path)) ?? [:]
            let modified = attributes[.modificationDate] as? Date ?? Date()
            let name = copy.original.lastPathComponent
            let entry = TarEntry(name: name, mode: copy.mode, modified: modified, contents: contents)
            try Restorer.write(entry, to: copy.original)
        }
        try remove(copies, base: base)
    }
}
