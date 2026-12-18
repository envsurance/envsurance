// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/FolderWatcherTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The folder watcher, with macOS's real file system events.
@Suite("Watching folders")
struct FolderWatcherTests {
    /// The first batch of changes, or nothing when none comes within `limit`.
    private func firstBatch(of watcher: FolderWatcher, within limit: Duration) async throws -> [FolderChange] {
        try await withThrowingTaskGroup(of: [FolderChange]?.self) { group in
            group.addTask {
                for await batch in watcher.changes {
                    return batch
                }
                return nil
            }
            group.addTask {
                try await Task.sleep(for: limit)
                return nil
            }
            let first = try await group.next() ?? nil
            group.cancelAll()
            return first ?? []
        }
    }

    @Test("A file written in a watched folder is reported as a file, and changes inside .git are not")
    func reportsChanges() async throws {
        let base = try TemporaryFolder()
        defer { base.remove() }
        let watcher = FolderWatcher()
        let started = await watcher.watch([base.url])
        try #require(started)
        try await Task.sleep(for: .milliseconds(500))
        try base.write(["app/.git/objects/ab": "object", "app/.env": "A=1\n"])
        let batch = try await firstBatch(of: watcher, within: .seconds(20))
        await watcher.stop()
        let reportsFile = batch.contains { $0.path.hasSuffix("/app/.env") && !$0.isFolder }
        let reportsGit = batch.contains { $0.path.contains("/.git/") }
        #expect(reportsFile)
        #expect(!reportsGit)
    }
}
