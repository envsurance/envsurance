// apps/macos/App/Notifications/Notifier.swift (envsurance)
import EnvsuranceCore
import Foundation
import UserNotifications

/// The notifications the app posts: a backup that failed, files backed up for the first time, and a new project
/// or folder that waits, with buttons to include it or leave it out. `Announcer` decides when one is due, and asks
/// for permission before it posts the first.
enum Notifier {
    /// The kind of notification with Include and Leave Out buttons.
    nonisolated static let waitingCategory = "waiting-group"
    /// The button that includes a waiting group.
    nonisolated static let includeAction = "include"
    /// The button that leaves a waiting group out.
    nonisolated static let leaveOutAction = "leave-out"
    /// Where a notification keeps the key of its waiting group.
    nonisolated static let groupKey = "group"
    /// How many new files a notification names before it counts the rest.
    private static let namedFiles = 3

    /// Tells macOS about the Include and Leave Out buttons. Runs at launch, before any notification can arrive.
    static func registerActions() {
        let include = UNNotificationAction(
            identifier: includeAction,
            title: String(localized: "Include"),
            options: []
        )
        let leaveOut = UNNotificationAction(
            identifier: leaveOutAction,
            title: String(localized: "Leave Out"),
            options: []
        )
        let category = UNNotificationCategory(
            identifier: waitingCategory,
            actions: [include, leaveOut],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    /// Whether macOS lets the app notify the user now. Asks the user nothing.
    nonisolated static func access() async -> NotificationAccess {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notAsked
        case .denied:
            return .off
        default:
            return .on
        }
    }

    /// Asks macOS for permission, and says whether it is given. macOS asks the user the first time only, and this
    /// waits for the answer as long as the user takes; after that it returns the answer without asking again.
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    /// Posts that a backup failed, with the reason. Returns false when macOS did not take it.
    static func postBackupFailed(_ reason: LocalizedStringResource) async -> Bool {
        await post(id: "backup-failed", title: String(localized: "Backup failed"), body: String(localized: reason))
    }

    /// Posts the files a backup saved for the first time, naming the first few by their path in the watched
    /// folder. Returns false when macOS did not take it.
    static func postNewFiles(_ files: [ArrivedFile]) async -> Bool {
        var names = files.prefix(namedFiles).map(\.path)
        let more = files.count - names.count
        if more > 0 {
            names.append(plain(AttributedString(localized: "^[\(more) more file](inflect: true)")))
        }
        return await post(
            id: "new-files",
            title: String(localized: "New files backed up"),
            body: names.formatted(.list(type: .and))
        )
    }

    /// Posts a project or folder that waits for the user, with Include and Leave Out buttons. Returns false when
    /// macOS did not take it.
    static func postWaiting(_ group: WaitingGroup) async -> Bool {
        let title: String
        if group.group.isProject {
            title = String(localized: "New project: \(group.name)")
        } else if group.group.path.isEmpty {
            title = String(localized: "New files in \(group.name)")
        } else {
            title = String(localized: "New folder: \(group.name)")
        }
        let body = plain(AttributedString(localized: """
            ^[\(group.files) file](inflect: true) to back up. Include them in your backups, or leave them out.
            """))
        return await post(
            id: waitingID(group.group.key),
            title: title,
            body: body,
            category: waitingCategory,
            group: group.group.key
        )
    }

    /// Takes away the notification of a group the user decided on.
    static func removeWaiting(_ key: String) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [waitingID(key)])
    }

    private static func waitingID(_ key: String) -> String {
        "waiting-" + key
    }

    /// The text of a localized string whose markdown made words agree with a number, as "1 file" or "2 files".
    private static func plain(_ text: AttributedString) -> String {
        String(text.characters)
    }

    /// Posts a notification. A later one with the same id replaces it. The content is made here, right before macOS
    /// takes it, so nothing else holds it while it is handed over.
    private static func post(
        id: String,
        title: String,
        body: String,
        category: String? = nil,
        group key: String? = nil
    ) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let category {
            content.categoryIdentifier = category
        }
        if let key {
            content.userInfo = [groupKey: key]
        }
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
            return true
        } catch {
            return false
        }
    }
}
