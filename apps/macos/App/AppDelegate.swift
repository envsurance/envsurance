// apps/macos/App/AppDelegate.swift (envsurance)
import AppKit
import UserNotifications

/// Starts the app's work at launch and answers macOS: opening the app again shows a window, a notification's
/// buttons reach the app even when it was not running, and a Mac that wakes catches up on missed backups.
///
/// It keeps NSObject's own initializer: the app's state is made the first time something asks for it, on the main
/// actor, so nothing of the main actor runs while NSObject builds the delegate.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) lazy var model = AppModel()
    private(set) lazy var windows = WindowRouter(model: model)
    private lazy var notifications = NotificationHandler(model: model, windows: windows)
    private var wakeObserver: (any NSObjectProtocol)?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Set before launch ends, so a click on a notification that started the app reaches it.
        UNUserNotificationCenter.current().delegate = notifications
        Notifier.registerActions()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        windows.start()
        model.start()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [model] _ in
            // Notifications posted to the main queue arrive on the main actor.
            MainActor.assumeIsolated {
                model.wake()
            }
        }
        if model.needsSetup {
            windows.showSetup()
        }
    }

    /// Looks whether macOS lets the app notify the user, which they may just have changed in System Settings.
    func applicationDidBecomeActive(_ notification: Notification) {
        Task {
            await model.announcer.refresh()
        }
    }

    /// Opening the app again, from Finder, Spotlight or the Dock, shows Backups, or setup until it has finished.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if model.needsSetup {
            windows.showSetup()
        } else {
            windows.showBackups()
        }
        return false
    }

    /// Closing the last window leaves the app running in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
