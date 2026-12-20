// apps/macos/App/StartupSwitches.swift (envsurance)
import OSLog
import SwiftUI

/// The switches of the last setup step and of Settings: open at login, new files and projects, and failed backups.
struct StartupSwitches: View {
    @Environment(AppModel.self) private var model
    @State private var opensAtLogin = LoginItem.isOn
    @State private var note: LocalizedStringResource?
    /// Whether the note is about the login item, which the user can switch in System Settings themselves.
    @State private var pointsToLoginItems = false
    private let logger = Logger(subsystem: "com.envsurance.app", category: "login")

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                "Open Envsurance when I log in",
                isOn: Binding(get: { opensAtLogin }, set: { on in setOpensAtLogin(on) })
            )
            Toggle(
                "Tell me about new files and projects",
                isOn: Binding(
                    get: { model.settings.notifyAboutArrivals },
                    set: { on in
                        Task {
                            await setNotifyAboutArrivals(on)
                        }
                    }
                )
            )
            Toggle(
                "Notify me if a backup fails",
                isOn: Binding(
                    get: { model.settings.notifyOnFailure },
                    set: { on in
                        Task {
                            await setNotify(on)
                        }
                    }
                )
            )
            Text("""
                New files in a project Envsurance backs up go into the next backup. A new project waits until you \
                include it or leave it out, from the notification, the menu, or Backups.
                """)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if pointsToLoginItems {
                Button("Open Login Items") {
                    LoginItem.openSettings()
                }
            }
        }
        .toggleStyle(.switch)
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            pointsToLoginItems = LoginItem.needsApproval
            note = LoginItem.needsApproval
                ? "Allow Envsurance in System Settings, under General, then Login Items."
                : nil
        } catch {
            let failure = error as NSError
            logger.error(
                "The login item did not change: \(failure.domain, privacy: .public) \(failure.code, privacy: .public)"
            )
            pointsToLoginItems = true
            if LoginItem.needsApproval {
                note = "macOS is waiting for you to allow Envsurance in System Settings, under General, Login Items."
            } else {
                note = """
                    macOS didn't change the login item: \(failure.localizedDescription) If Login Items lists \
                    Envsurance, switch it there.
                    """
            }
        }
        opensAtLogin = LoginItem.isOn
    }

    private func setNotify(_ on: Bool) async {
        let done = await model.setNotifyOnFailure(on)
        note = done ? nil : "Turn on notifications for Envsurance in System Settings, then try again."
    }

    private func setNotifyAboutArrivals(_ on: Bool) async {
        let done = await model.setNotifyAboutArrivals(on)
        note = done ? nil : "Turn on notifications for Envsurance in System Settings, then try again."
    }
}
