// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/BackupRunner.swift (envsurance)
import Foundation

/// Takes one snapshot: scans the watched folders, packs the files it saves into a tar archive in memory,
/// compresses it, encrypts it with age to the post-quantum key, checks the header age wrote, and moves the
/// finished file into this Mac's snapshot folder. Nothing unencrypted is written to disk, and a snapshot that
/// is not finished never appears under its name.
public struct BackupRunner: Sendable {
    /// The age helpers.
    public let age: AgeTool

    /// A runner that encrypts with these helpers.
    public init(age: AgeTool) {
        self.age = age
    }

    /// Runs the backup. In this package an `async` function runs away from the caller's actor, so a backup
    /// started from the app's main thread never holds it up.
    public func run(_ request: BackupRequest) async throws -> BackupOutcome {
        guard !request.roots.isEmpty else {
            throw BackupError.noFolders
        }
        let scan: ScanResult
        do {
            scan = try FileScanner(rules: request.selection.rules).scan(request.roots.map(\.url))
        } catch ScanError.missingFolder(let path) {
            throw BackupError.missingFolder(path)
        } catch ScanError.unreadableFolder(let path) {
            throw BackupError.unreadableFolder(path)
        }
        let plan = BackupPlan(scan: scan, roots: request.roots, leftOut: request.leftOut)
        var rootNames: [PickedFolder.ID: String] = [:]
        for root in request.roots {
            rootNames[root.id] = root.url.lastPathComponent
        }
        let sorted = Arrivals.sort(
            plan.included,
            knownFiles: request.knownFiles,
            knownGroups: request.knownGroups,
            knownFolders: request.knownFolders,
            rootNames: rootNames
        )
        let packed = pack(sorted.backUp, request: request)
        let notes = BackupNotes(
            tooLarge: packed.tooLarge,
            unreadable: packed.unreadable + scan.warnings.count,
            arrivals: sorted.arrivals
        )
        guard !packed.entries.isEmpty else {
            // Everything found waits for the user: nothing to save yet, and nothing has failed.
            if !sorted.arrivals.waiting.isEmpty {
                return .unchanged(files: 0, projects: 0, notes: notes)
            }
            throw BackupError.nothingToBackUp
        }
        let fingerprint = Fingerprint.of(packed.entries)
        let projects = BackupPlan.projectCount(of: packed.files)
        if fingerprint == request.previousFingerprint {
            return .unchanged(files: packed.entries.count, projects: projects, notes: notes)
        }
        let compressed: Data
        do {
            compressed = try Gzip.compress(TarArchive.make(packed.entries))
        } catch {
            throw BackupError.compressionFailed
        }
        let fileName = SnapshotName.make(for: request.date)
        try await write(compressed, named: fileName, into: request.snapshotFolder, recipient: request.recipient)
        let record = BackupRecord(
            date: request.date,
            fileName: fileName,
            files: packed.entries.count,
            projects: projects,
            fingerprint: fingerprint
        )
        return .saved(record, notes: notes)
    }

    /// Saves a snapshot of exactly `files` as they are now, such as the files a restore is about to replace,
    /// so the restore can be undone from it. A file that is gone is passed over; one that is there and can't be saved
    /// is thrown as `notSavedFirst`, as nothing may replace it. The size a backup leaves files out at does not count
    /// here, only what a snapshot may hold in all. Returns nil when no file is left to save.
    public func saveExact(
        _ files: [URL],
        home: URL,
        snapshotFolder: URL,
        recipient: String,
        date: Date
    ) async throws -> BackupRecord? {
        let manager = FileManager.default
        var entries: [TarEntry] = []
        var names = Set<String>()
        var room = Gunzip.defaultLimit
        for url in files {
            let path = url.path(percentEncoded: false)
            let name = EntryName.make(for: url, home: home)
            guard manager.fileExists(atPath: path), names.insert(name).inserted else {
                continue
            }
            guard let contents = manager.contents(atPath: path), contents.count <= room else {
                throw BackupError.notSavedFirst(path)
            }
            room -= contents.count
            // Permissions and the time that cannot be read fall back to private and now; the contents are what
            // an undo needs.
            let attributes = (try? manager.attributesOfItem(atPath: path)) ?? [:]
            let mode = (attributes[.posixPermissions] as? Int ?? 0o600) & 0o777
            let modified = attributes[.modificationDate] as? Date ?? date
            entries.append(TarEntry(name: name, mode: mode, modified: modified, contents: contents))
        }
        guard !entries.isEmpty else {
            return nil
        }
        let compressed: Data
        do {
            compressed = try Gzip.compress(TarArchive.make(entries))
        } catch {
            throw BackupError.compressionFailed
        }
        let fileName = SnapshotName.make(for: date)
        try await write(compressed, named: fileName, into: snapshotFolder, recipient: recipient)
        return BackupRecord(
            date: date,
            fileName: fileName,
            files: entries.count,
            projects: 0,
            fingerprint: Fingerprint.of(entries),
            isBeforeRestore: true
        )
    }

    /// What `pack` read: the entries, the files they came from, and what it passed over.
    private struct Packed {
        var entries: [TarEntry] = []
        var files: [PlannedFile] = []
        var tooLarge = 0
        var unreadable = 0
    }

    /// Reads each file into an archive entry. A file over the size limit, one that cannot be read any more,
    /// and a second path to a file already read are passed over.
    private func pack(_ included: [PlannedFile], request: BackupRequest) -> Packed {
        var packed = Packed()
        var names = Set<String>()
        for planned in included {
            guard planned.file.size <= Presets.maxFileBytes else {
                packed.tooLarge += 1
                continue
            }
            let url = planned.file.url
            let contents: Data
            let attributes: [FileAttributeKey: Any]
            do {
                contents = try Data(contentsOf: url)
                attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
            } catch {
                // Deleted or locked since the scan: the snapshot goes ahead without it, and the notes count it.
                packed.unreadable += 1
                continue
            }
            guard contents.count <= Presets.maxFileBytes else {
                packed.tooLarge += 1
                continue
            }
            let name = EntryName.make(for: url, home: request.home)
            guard names.insert(name).inserted else {
                continue
            }
            let mode = (attributes[.posixPermissions] as? Int ?? 0o600) & 0o777
            let modified = attributes[.modificationDate] as? Date ?? request.date
            packed.entries.append(TarEntry(name: name, mode: mode, modified: modified, contents: contents))
            packed.files.append(planned)
        }
        return packed
    }

    /// Encrypts `compressed` into a temporary file in the app's container, checks its header, then moves it
    /// into the snapshot folder under `fileName`, never over a file that is already there.
    private func write(_ compressed: Data, named fileName: String, into folder: URL, recipient: String) async throws {
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw BackupError.snapshotFolderNotWritable(folder.path(percentEncoded: false))
        }
        let target = folder.appending(path: fileName, directoryHint: .notDirectory)
        guard !manager.fileExists(atPath: target.path(percentEncoded: false)) else {
            throw BackupError.snapshotExists(fileName)
        }
        let partial = manager.temporaryDirectory
            .appending(path: "envsurance-\(UUID().uuidString).partial", directoryHint: .notDirectory)
        guard manager.createFile(
            atPath: partial.path(percentEncoded: false),
            contents: nil,
            attributes: [.posixPermissions: 0o600]
        ) else {
            throw BackupError.notSaved("could not create a temporary file")
        }
        // Gone after the move. A leftover from a failure holds only encrypted bytes, so a failed removal
        // changes nothing.
        defer { try? manager.removeItem(at: partial) }
        try await encrypt(compressed, into: partial, recipient: recipient)
        guard try AgeFormat.stanzaTypes(in: headerStart(of: partial)) == [AgeFormat.postQuantumStanza] else {
            throw BackupError.notPostQuantum
        }
        do {
            try manager.moveItem(at: partial, to: target)
        } catch {
            if manager.fileExists(atPath: target.path(percentEncoded: false)) {
                throw BackupError.snapshotExists(fileName)
            }
            throw BackupError.notSaved(error.localizedDescription)
        }
    }

    private func encrypt(_ compressed: Data, into file: URL, recipient: String) async throws {
        let handle: FileHandle
        do {
            handle = try FileHandle(forWritingTo: file)
        } catch {
            throw BackupError.notSaved(error.localizedDescription)
        }
        do {
            try await age.encrypt(compressed, to: recipient, writingTo: handle)
        } catch let failure as AgeError {
            // The snapshot has failed already. Closing the handle cannot change that.
            try? handle.close()
            throw BackupError.encryption(failure)
        } catch {
            // As above: the error that ends the backup is the one thrown here.
            try? handle.close()
            throw BackupError.notSaved(error.localizedDescription)
        }
        do {
            try handle.close()
        } catch {
            throw BackupError.notSaved(error.localizedDescription)
        }
    }

    /// The first 16 KB of the file: more than an age header with one post-quantum stanza takes.
    private func headerStart(of file: URL) throws -> Data {
        do {
            let reader = try FileHandle(forReadingFrom: file)
            defer {
                // Reading is over. A handle that fails to close leaks nothing that is written.
                try? reader.close()
            }
            return try reader.read(upToCount: 16_384) ?? Data()
        } catch {
            throw BackupError.notSaved(error.localizedDescription)
        }
    }
}
