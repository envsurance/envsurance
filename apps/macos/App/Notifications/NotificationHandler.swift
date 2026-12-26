// apps/macos/App/Notifications/NotificationHandler.swift (envsurance)
import AppKit
import UserNotifications

/// Answers the user's clicks on the app's notifications: Include and Leave Out decide on a waiting project, and a
/// click on the notification itself opens Backups. macOS also shows the notifications while the app is in front.
final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate {
    private let model: AppModel
    private let windows: WindowRouter

    init(model: AppModel, windows: WindowRouter) {
        self.model = model
        self.windows = windows
        super.init()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let action = response.actionIdentifier
        let group = response.notification.request.content.userInfo[Notifier.groupKey] as? String
        await respond(to: action, group: group)
    }

    /// Does what the click asked for.
    private func respond(to action: String, group: String?) async {
        switch action {
        case Notifier.includeAction:
            if let group {
                await model.decide(groupKey: group, include: true)
            }
        case Notifier.leaveOutAction:
            if let group {
                await model.decide(groupKey: group, include: false)
            }
        default:
            if model.needsSetup {
                windows.showSetup()
            } else {
                windows.showBackups()
            }
        }
    }
}
