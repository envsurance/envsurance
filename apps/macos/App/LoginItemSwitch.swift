// apps/macos/App/LoginItemSwitch.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Whether Envsurance opens when the user logs in: a switch, where macOS lets this copy of the app have one, with what
/// the user does next when macOS waits for them, refused, or keeps the setting with another copy.
struct LoginItemSwitch: View {
    let loginItem: LoginItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch loginItem.report.control {
            case .toggle(let isOn):
                Toggle(isOn: Binding(get: { isOn }, set: { on in loginItem.set(on) })) {
                    title
                }
            case .fixed(let isOn):
                Toggle(isOn: .constant(isOn)) {
                    title
                }
                .disabled(true)
            case .elsewhere:
                HStack(spacing: 8) {
                    title
                    Text("Set in System Settings")
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let advice = loginItem.report.advice {
                VStack(alignment: .leading, spacing: 8) {
                    Text(words(for: advice))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if advice != .releaseOnly {
                        buttons
                    }
                }
                .padding(.bottom, 6)
            }
        }
        .onAppear {
            loginItem.refresh()
        }
    }

    private var title: some View {
        Text("Open Envsurance when I log in")
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button("Open Login Items") {
                LoginItem.openSettings()
            }
            .mainButton()
            if loginItem.report.canTryAgain {
                Button("Try Again") {
                    loginItem.set(true)
                }
            }
        }
    }

    private func words(for advice: LoginItemAdvice) -> LocalizedStringResource {
        switch advice {
        case .allow:
            return "Envsurance is switched off in System Settings. Switch it on there, under General, then Login Items."
        case .held(opened: false):
            return """
                macOS doesn't let this copy of Envsurance see or change this setting, because another copy made it. \
                If Envsurance is listed in System Settings under Open at Login, it opens when you log in. If it \
                isn't, add it there with the plus button.
                """
        case .held(opened: true):
            return """
                macOS opened Envsurance when you logged in. Another copy of the app made that setting, or it was added \
                in System Settings, so this copy can't switch it off. You can, there under Open at Login.
                """
        case .releaseOnly:
            return """
                Only the Envsurance you download can switch this on. macOS would tie the setting to this build, and \
                no other copy could change it later.
                """
        case .refused(let reason?):
            return "macOS didn't change the login item. It says: \(reason)"
        case .refused(nil):
            return "macOS didn't change the login item. Look under Open at Login in System Settings."
        }
    }
}
