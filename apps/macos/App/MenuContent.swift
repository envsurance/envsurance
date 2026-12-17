// apps/macos/App/MenuContent.swift (envsurance)
import AppKit
import EnvsuranceCore
import SwiftUI

/// The menu under the menu bar icon: what the last backup did, Back Up Now, the backup folder, Settings,
/// Support and Quit.
struct MenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if model.needsSetup {
            Text("Not set up yet")
            Button("Set Up Envsurance…") {
                NSApplication.shared.activate()
                openWindow(id: SetupView.windowID)
            }
        } else {
            status
            Divider()
            Button("Back Up Now") {
                Task {
                    await model.backUpNow()
                }
            }
            .keyboardShortcut("b")
            .disabled(model.backup.isRunning)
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
                Text("Backed up \(last.date, format: .relative(presentation: .named))")
                Text("^[\(last.files) file](inflect: true) from ^[\(last.projects) project](inflect: true)")
            } else {
                Text("No backup yet")
            }
            if case .unchanged(let checked) = model.backup {
                Text("Checked \(checked, format: .relative(presentation: .named)), no changes")
            }
        }
    }
}
