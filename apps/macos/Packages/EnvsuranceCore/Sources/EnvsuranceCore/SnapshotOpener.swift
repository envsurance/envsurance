// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/SnapshotOpener.swift (envsurance)
import Foundation

/// Opens a snapshot with its key and reads the files it holds, in memory. The snapshot is copied into the app's
/// own temporary folder first, the one place the age helper may read a file by name inside the sandbox; the key
/// reaches age through a pipe, and what age decrypts comes back through a pipe. Nothing decrypted is written to
/// disk here: only a restore writes files, and only where the user asked.
public struct SnapshotOpener: Sendable {
    /// The age helpers.
    public let age: AgeTool

    /// An opener that decrypts with these helpers.
    public init(age: AgeTool) {
        self.age = age
    }

    /// The files in the snapshot at `snapshot`, opened with the key `identity`, as `AgeFormat.identity(from:)`
    /// gives it. A key that is not this snapshot's throws `AgeError.wrongKey`.
    public func entries(of snapshot: URL, identity: String) async throws -> [TarEntry] {
        let manager = FileManager.default
        let copy = manager.temporaryDirectory
            .appending(path: "envsurance-\(UUID().uuidString).age", directoryHint: .notDirectory)
        do {
            try manager.copyItem(at: snapshot, to: copy)
        } catch {
            throw RestoreError.notCopied(error.localizedDescription)
        }
        // The copy holds encrypted bytes only. A failed removal leaves nothing anyone could read without the key.
        defer { try? manager.removeItem(at: copy) }
        let compressed = try await age.open(copy, identity: identity)
        do {
            return try TarReader.entries(in: Gunzip.decompress(compressed))
        } catch {
            throw RestoreError.damaged
        }
    }
}
