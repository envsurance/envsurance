// apps/macos/App/MenuContent.swift (envsurance)
import AppKit
import EnvsuranceCore
import SwiftUI

/// The menu under the menu bar icon: what the last check did and whether a change waits for the next one, what
/// waits for the user, Back Up Now, restoring, the backup folder, Settings, Support and Quit.
struct MenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowRouter.self) private var windows
    @Environment(\.openURL) private var openURL
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if model.needsSetup {
            Text("Not set up yet")
            Button("Set Up Envsurance…") {
                windows.showSetup()
            }
        } else {
            status
            if !model.waiting.isEmpty {
                Divider()
                Text("Waiting for you")
                ForEach(model.waiting) { waiting in
                    Menu {
                        Button("Include in Backups") {
                            Task {
                                await model.decide(groupKey: waiting.group.key, include: true)
                            }
                        }
                        Button("Leave Out") {
                            Task {
                                await model.decide(groupKey: waiting.group.key, include: false)
                            }
                        }
                    } label: {
                        WaitingText.title(waiting)
                    }
                }
            }
            Divider()
            Button("Back Up Now") {
                Task {
                    await model.backUpNow()
                }
            }
            .keyboardShortcut("b")
            .disabled(model.backup.isRunning)
            Button("Restore…") {
                windows.showBackups()
            }
            .keyboardShortcut("r")
            recent
            Button("Open Backup Folder") {
                model.openBackupFolder()
            }
            Divider()
            Button("Settings…") {
                NSApplication.shared.activate()
                openSettings()
            }
            .keyboardShortcut(",")
        }
        Button("Support Envsurance") {
            openURL(Links.support)
        }
        Divider()
        Button("Quit Envsurance") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    @ViewBuilder
    private var status: some View {
        switch model.backup {
        case .running:
            Text("Backing up…")
        case .failed(let reason):
            Text("The last backup failed")
            Text(reason)
        case .idle, .unchanged:
            if let last = model.settings.lastBackup {
                Text("Backed up \(relative(last.date))")
                Text("^[\(last.files) file](inflect: true) from ^[\(last.projects) project](inflect: true)")
            } else {
                Text("No backup yet")
            }
            if case .unchanged(let checked) = model.backup {
                Text("Checked \(relative(checked)), no changes")
            }
        }
        if model.isChangeWaiting, !model.backup.isRunning {
            Text("Saw a change, backing up in about a minute")
        }
    }

    /// This Mac's latest snapshots: each opens Backups with it chosen.
    private var recent: some View {
        Menu("Recent Backups") {
            if model.recentBackups.isEmpty {
                Text("No backups yet")
            }
            ForEach(model.recentBackups, id: \.fileName) { record in
                Button {
                    windows.showBackups(selecting: snapshotID(of: record))
                } label: {
                    if record.isBeforeRestore == true {
                        Text("Before a restore, \(record.date, format: Self.dateStyle)")
                    } else {
                        Text("\(record.date, format: Self.dateStyle), ^[\(record.files) file](inflect: true)")
                    }
                }
            }
            Divider()
            Button("All Backups…") {
                windows.showBackups()
            }
        }
    }

    private static let dateStyle = Date.FormatStyle.dateTime.month(.abbreviated).day().hour().minute()

    /// The id Backups knows a snapshot of this Mac by.
    private func snapshotID(of record: BackupRecord) -> SnapshotFile.ID? {
        model.settings.destination.map { $0.macFolderName + "/" + record.fileName }
    }

    /// How long ago `date` was, counted from the app's clock, which moves every 30 seconds while the app runs.
    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(for: min(date, model.now), relativeTo: model.now)
    }
}
