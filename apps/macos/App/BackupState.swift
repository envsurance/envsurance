// apps/macos/App/BackupState.swift (envsurance)
import Foundation

/// What the menu says about Back Up Now.
enum BackupState {
    /// Nothing is running, and the last run, if any, went well.
    case idle
    /// A backup is running.
    case running
    /// The last run found nothing changed at this time.
    case unchanged(Date)
    /// The last run failed, for this reason.
    case failed(LocalizedStringResource)

    var isRunning: Bool {
        if case .running = self {
            return true
        }
        return false
    }
}
