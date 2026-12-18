// apps/macos/App/RestorePane.swift (envsurance)
import SwiftUI

/// The right side of Backups: what to do with the chosen backup, at each stage of its restore.
struct RestorePane: View {
    @Bindable var restore: RestoreModel
    /// Asks for the folders files may go back into, during setup's restore. Nil once setup is done: the watched
    /// folders are those folders then.
    let allowFolders: (() -> Void)?

    var body: some View {
        switch restore.stage {
        case .choose:
            ContentUnavailableView {
                Label("Choose a Backup", systemImage: "clock.arrow.circlepath")
            } description: {
                Text("Pick a backup on the left to see the files it holds. Opening one takes your key.")
            }
        case .locked, .opening:
            if let snapshot = restore.selected {
                KeyEntry(restore: restore, snapshot: snapshot)
            }
        case .opened, .working:
            if let opened = restore.opened {
                RestoreFiles(restore: restore, opened: opened, allowFolders: allowFolders)
            }
        case .done(let outcome):
            RestoreDone(restore: restore, outcome: outcome)
        }
    }
}
