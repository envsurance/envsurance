// apps/macos/App/StartupSwitches.swift (envsurance)
import SwiftUI

/// The switches of the last setup step and of Settings: open at login, new files and projects, and failed backups.
struct StartupSwitches: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LoginItemSwitch(loginItem: model.loginItem)
            Toggle(
                "Tell me about new files and projects",
                isOn: Binding(
                    get: { model.settings.notifyAboutArrivals },
                    set: { on in
                        model.update { $0.notifyAboutArrivals = on }
                        ask(if: on)
                    }
                )
            )
            Toggle(
                "Notify me if a backup fails",
                isOn: Binding(
                    get: { model.settings.notifyOnFailure },
                    set: { on in
                        model.update { $0.notifyOnFailure = on }
                        ask(if: on)
                    }
                )
            )
            if model.settings.notifyAboutArrivals || model.settings.notifyOnFailure {
                NotificationStatus()
            }
            Text("""
                New files in a project Envsurance backs up go into the next backup. A new project waits until you \
                include it or leave it out, from the notification, the menu, or Backups.
                """)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.switch)
        .task {
            await model.announcer.refresh()
        }
    }

    /// Asks macOS to allow notifications as soon as the user wants one. It asks the user the first time only.
    private func ask(if isWanted: Bool) {
        if isWanted {
            Task {
                await model.announcer.ask()
            }
        }
    }
}
