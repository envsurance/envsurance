// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/HistoryReader.swift (envsurance)
import Foundation

/// Opens a Mac's backups with one key and brings together every version of every file they hold, in memory. A backup
/// takes a moment to open, so a few open at once, and `progress` tells how many are done.
public struct HistoryReader: Sendable {
    /// What opens each backup.
    public let opener: SnapshotOpener
    /// How many backups open at once: each one runs a helper of its own.
    private static let atOnce = 4

    /// A reader that opens backups with these helpers.
    public init(opener: SnapshotOpener) {
        self.opener = opener
    }

    /// What one backup gave.
    private enum Answer: Sendable {
        case entries(SnapshotFile, [TarEntry])
        case otherKey
        case unreadable
    }

    /// Reads `snapshots` with the key `identity`. A backup made with another key, or one that is damaged or not
    /// downloaded, is counted and passed over; when no backup opens and at least one needs another key, that is
    /// thrown as `AgeError.wrongKey`. Stops with `CancellationError` when its task is cancelled.
    public func read(
        _ snapshots: [SnapshotFile],
        identity: String,
        progress: @Sendable (Int) async -> Void
    ) async throws -> HistoryReading {
        var backups: [(snapshot: SnapshotFile, entries: [TarEntry])] = []
        var withOtherKey = 0
        var unreadable = 0
        var done = 0
        try await withThrowingTaskGroup(of: Answer.self) { group in
            var waiting = snapshots.makeIterator()
            for _ in 0..<HistoryReader.atOnce {
                if let snapshot = waiting.next() {
                    group.addTask { try await answer(of: snapshot, identity: identity) }
                }
            }
            while let answer = try await group.next() {
                switch answer {
                case .entries(let snapshot, let entries):
                    backups.append((snapshot, entries))
                case .otherKey:
                    withOtherKey += 1
                case .unreadable:
                    unreadable += 1
                }
                done += 1
                await progress(done)
                try Task.checkCancellation()
                if let snapshot = waiting.next() {
                    group.addTask { try await self.answer(of: snapshot, identity: identity) }
                }
            }
        }
        if backups.isEmpty, withOtherKey > 0 {
            throw AgeError.wrongKey
        }
        return HistoryReading(
            files: FileHistory.of(backups),
            opened: backups.count,
            withOtherKey: withOtherKey,
            unreadable: unreadable
        )
    }

    /// Opens one backup. A key that is no key, or a helper that is missing, would fail for every backup, so those
    /// are thrown; anything wrong with this one backup is an answer.
    private func answer(of snapshot: SnapshotFile, identity: String) async throws -> Answer {
        do {
            return .entries(snapshot, try await opener.entries(of: snapshot.url, identity: identity))
        } catch AgeError.wrongKey {
            return .otherKey
        } catch AgeError.failed(_) {
            return .unreadable
        } catch is RestoreError {
            return .unreadable
        }
    }
}
