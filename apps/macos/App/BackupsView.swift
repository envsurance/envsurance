// apps/macos/App/BackupsView.swift (envsurance)
import SwiftUI

/// Backups: what waits for the user, every backup in the backup folder, and the restore of the chosen one. The
/// Backups window and the Backups tab of Settings show it.
struct BackupsView: View {
    @Environment(AppModel.self) private var model
    @Bindable var restore: RestoreModel

    var body: some View {
        VStack(spacing: 0) {
            if !model.waiting.isEmpty {
                WaitingList()
                Divider()
            }
            HStack(spacing: 0) {
                SnapshotList(restore: restore)
                    .frame(width: 290)
                Divider()
                RestorePane(restore: restore, allowFolders: nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .tint(Theme.brand)
        .task {
            if let places = model.restorePlaces {
                restore.load(places: places, selecting: restore.selectedID)
            }
        }
    }
}
