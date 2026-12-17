// apps/macos/App/StartupSwitches.swift (envsurance)
import SwiftUI

/// The two switches of the last setup step and of Settings: open at login, and notify when a backup fails.
struct StartupSwitches: View {
    @Environment(AppModel.self) private var model
    @State private var opensAtLogin = LoginItem.isOn
    @State private var note: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                "Open Envsurance when I log in",
                isOn: Binding(get: { opensAtLogin }, set: { on in setOpensAtLogin(on) })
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
            if let note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch)
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            note = LoginItem.needsApproval
                ? "Allow Envsurance in System Settings, under General, then Login Items."
                : nil
        } catch {
            note = "macOS didn't change the login item: \(error.localizedDescription)"
        }
        opensAtLogin = LoginItem.isOn
    }

    private func setNotify(_ on: Bool) async {
        let done = await model.setNotifyOnFailure(on)
        note = done ? nil : "Turn on notifications for Envsurance in System Settings, then try again."
    }
}
