// apps/macos/App/Notifications/NotificationStatus.swift (envsurance)
import AppKit
import SwiftUI

/// What stands between a switch for notifications and the notifications themselves: macOS shows none until the user
/// allows them, once, and none while they are off in System Settings. Shows the button for either, and nothing when
/// they are on. The button stays usable while macOS waits for the answer, since its message is easy to miss.
struct NotificationStatus: View {
    @Environment(AppModel.self) private var model
    /// Where System Settings lists the app's notifications.
    private static let settings = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"

    var body: some View {
        Group {
            switch model.announcer.access {
            case .notAsked:
                HStack(spacing: 10) {
                    Button("Turn On Notifications") {
                        Task {
                            await model.announcer.ask()
                        }
                    }
                    .mainButton()
                    if model.announcer.isAsking {
                        Text("Choose Allow in the message macOS shows at the top right of the screen.")
                    } else {
                        Text("macOS shows none from Envsurance until you allow them.")
                    }
                }
            case .off:
                HStack(spacing: 10) {
                    Button("Open Notification Settings") {
                        openSettings()
                    }
                    .mainButton()
                    Text("Notifications from Envsurance are off in System Settings.")
                }
            case .unknown, .on:
                EmptyView()
            }
        }
        .font(.callout)
    }

    /// Opens System Settings at Notifications, with Envsurance chosen where macOS supports it.
    private func openSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "\(Self.settings)?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }
}
