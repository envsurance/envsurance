// apps/macos/App/BackupsView.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Backups: what waits for the user, then the backup folder in one of two ways: by date, every backup and the restore
/// of the chosen one, or by file, the history of each file as a book. The Backups window and the Backups tab of
/// Settings show it.
struct BackupsView: View {
    @Environment(AppModel.self) private var model
    @Bindable var restore: RestoreModel
    @Bindable var history: HistoryModel

    var body: some View {
        VStack(spacing: 0) {
            if !model.waiting.isEmpty {
                WaitingList()
                Divider()
            }
            if let places = model.restorePlaces, !checks.isEmpty {
                RestoreCheckList(checks: checks, places: places) {
                    reload()
                }
                Divider()
            }
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Picker("Show backups", selection: $history.isShown) {
                        Text("By Date").tag(false)
                        Text("By File").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(12)
                    if history.isShown {
                        HistoryFileList(history: history)
                    } else {
                        SnapshotList(restore: restore)
                    }
                }
                .frame(width: 290)
                Divider()
                Group {
                    if history.isShown {
                        HistoryPane(history: history, restore: take)
                    } else {
                        RestorePane(restore: restore, allowFolders: nil)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .tint(Theme.brand)
        .task {
            reload()
        }
        .onChange(of: restore.snapshots) {
            passOn()
        }
    }

    /// The restores that wait for an answer, without the one whose last screen asks already.
    private var checks: [RestoreCheck] {
        var asked: RestoreCheck.ID?
        if !history.isShown, case .done(.putBack(_, _, let check)) = restore.stage {
            asked = check
        }
        return model.checks.open.filter { $0.id != asked }
    }

    /// Reads the backup folder again.
    private func reload() {
        if let places = model.restorePlaces {
            restore.load(places: places, selecting: restore.selectedID)
        }
        passOn()
    }

    /// Hands the backups that were read to the history, so the folder is read once for both.
    private func passOn() {
        if let places = restore.places {
            history.load(places: places, snapshots: restore.snapshots, slots: restore.prompt.slots)
        }
    }

    /// Takes a version from the history into a restore, which the by date side shows.
    private func take(_ version: FileVersion) {
        guard let recipient = history.recipient else {
            return
        }
        restore.take(version, recipient: recipient)
        history.isShown = false
    }
}
