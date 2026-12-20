// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/FolderWatcherTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// The folder watcher, with macOS's real file system events.
@Suite("Watching folders")
struct FolderWatcherTests {
    /// Every change reported until `enough` holds for what came so far, or until `limit` passes. The changes
    /// that came before the limit count either way.
    private func changes(
        of watcher: FolderWatcher,
        within limit: Duration,
        until enough: @escaping @Sendable ([FolderChange]) -> Bool
    ) async -> [FolderChange] {
        await withTaskGroup(of: [FolderChange]?.self) { group in
            group.addTask {
                var seen: [FolderChange] = []
                // The stream ends this loop when the group cancels the task at the limit.
                for await batch in watcher.changes {
                    seen += batch
                    if enough(seen) {
                        break
                    }
                }
                return seen
            }
            group.addTask {
                // Ends at the limit, or sooner when the group cancels it because the changes came first.
                try? await Task.sleep(for: limit)
                return nil
            }
            var seen: [FolderChange] = []
            for await result in group {
                if let result {
                    seen = result
                }
                group.cancelAll()
            }
            return seen
        }
    }

    /// Whether `change` is the env file the test writes, reported as a file.
    private static func isEnvFile(_ change: FolderChange) -> Bool {
        change.path.hasSuffix("/app/.env") && !change.isFolder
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
        // The file need not come in the first batch. On a busy Mac, such as a CI runner, macOS can report the
        // new folders, or the temporary folder made just before the watch began, in a batch of their own first.
        let seen = await changes(of: watcher, within: .seconds(20)) { seen in
            seen.contains(where: Self.isEnvFile)
        }
        await watcher.stop()
        #expect(seen.contains(where: Self.isEnvFile))
        #expect(!seen.contains { $0.path.contains("/.git/") })
    }
}
