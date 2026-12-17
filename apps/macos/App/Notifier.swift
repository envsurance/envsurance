// apps/macos/App/Notifier.swift (envsurance)
import Foundation
import UserNotifications

/// The one notification the app posts: a backup that failed. macOS asks the user for permission when the
/// switch for it is turned on, never before.
enum Notifier {
    /// Asks macOS for permission, and says whether it is given.
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    /// Posts that a backup failed, with the reason. Returns false when macOS did not take it.
    @discardableResult
    static func postBackupFailed(_ reason: LocalizedStringResource) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Backup failed")
        content.body = String(localized: reason)
        let request = UNNotificationRequest(identifier: "backup-failed", content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
            return true
        } catch {
            return false
        }
    }
}
