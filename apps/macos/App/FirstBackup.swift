// apps/macos/App/FirstBackup.swift (envsurance)
import Foundation

/// The first snapshot, which setup saves on its last step.
enum FirstBackup {
    case notStarted
    case running
    /// Saved, with how many files and projects it holds.
    case saved(files: Int, projects: Int)
    case failed(LocalizedStringResource)
}
