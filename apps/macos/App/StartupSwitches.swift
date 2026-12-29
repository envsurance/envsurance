// apps/macos/App/StartupSwitches.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The switches of the last setup step and of Settings: open at login, new files and projects, and failed backups.
struct StartupSwitches: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                "Open Envsurance when I log in",
                isOn: Binding(get: { model.loginItem.state == .on }, set: { on in model.loginItem.set(on) })
            )
            if let advice = model.loginItem.advice {
                loginItemAdvice(advice)
            }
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
        .onAppear {
            model.loginItem.refresh()
        }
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

    /// What the user does next about opening at login, with the button that leads there.
    private func loginItemAdvice(_ advice: LoginItemAdvice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(words(for: advice))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Login Items") {
                LoginItem.openSettings()
            }
            .mainButton()
        }
        .padding(.bottom, 6)
    }

    private func words(for advice: LoginItemAdvice) -> LocalizedStringResource {
        switch advice {
        case .allow:
            return "Envsurance is switched off in System Settings. Switch it on there, under General, then Login Items."
        case .notLetIn:
            return """
                macOS didn't let this copy of Envsurance change its login item. If Open at Login in System Settings \
                lists Envsurance, it opens when you log in already. To switch it from here, remove it there with the \
                minus button, then switch it on here again.
                """
        case .refused(let reason?):
            return "macOS didn't change the login item. It says: \(reason)"
        case .refused(nil):
            return "macOS didn't change the login item. Look under Open at Login in System Settings."
        }
    }
}
