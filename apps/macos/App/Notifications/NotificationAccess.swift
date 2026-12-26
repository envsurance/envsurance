// apps/macos/App/Notifications/NotificationAccess.swift (envsurance)

/// Whether macOS lets the app notify the user.
nonisolated enum NotificationAccess {
    /// Not read yet.
    case unknown
    /// macOS has not asked the user, so it shows none of the app's notifications.
    case notAsked
    /// The user said no, or switched them off in System Settings.
    case off
    /// macOS shows them.
    case on
}
