// apps/macos/App/WindowRouter.swift (envsurance)
import AppKit
import EnvsuranceCore
import Observation
import SwiftUI

/// The app's own windows, setup and Backups, which open from the menu, from a notification, and when the app is
/// opened again from Finder, Spotlight or the Dock. It also puts Envsurance in the Dock and the app switcher
/// while any of the app's windows is open, and takes it out when the last one closes: a menu bar app the user is
/// working in is easy to get back to, and one at rest stays out of the way.
@Observable
final class WindowRouter {
    /// The restore of the Backups window. What it opened is let go when the window closes.
    let restore: RestoreModel
    /// The history of files in the Backups window. What it opened is let go when the window closes.
    let history = HistoryModel()
    private let model: AppModel
    @ObservationIgnored private var setupWindow: NSWindow?
    @ObservationIgnored private var backupsWindow: NSWindow?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    init(model: AppModel) {
        self.model = model
        restore = RestoreModel(model: model)
    }

    /// Starts following the app's windows, for the Dock. Runs once, at launch.
    func start() {
        guard observers.isEmpty else {
            return
        }
        let center = NotificationCenter.default
        let opened = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didBecomeMainNotification,
            NSWindow.didDeminiaturizeNotification,
        ]
        for name in opened {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let router = self else {
                    return
                }
                // Notifications posted to the main queue arrive on the main actor.
                MainActor.assumeIsolated {
                    router.updateDock(closing: nil)
                }
            }
            observers.append(observer)
        }
        let closing = center.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let router = self else {
                return
            }
            let window = notification.object as? NSWindow
            // As above: the main queue is the main actor's.
            MainActor.assumeIsolated {
                router.windowWillClose(window)
            }
        }
        observers.append(closing)
    }

    // MARK: Windows

    /// Shows setup, making its window the first time.
    func showSetup() {
        let window = setupWindow ?? makeWindow(
            SetupWindowContent(model: model, close: { [weak self] in self?.closeSetup() }),
            title: "Set Up Envsurance",
            resizable: false
        )
        setupWindow = window
        present(window)
    }

    /// Closes setup, once it has finished.
    func closeSetup() {
        setupWindow?.close()
    }

    /// Shows Backups, with the snapshot `id` chosen when one is given (`SnapshotFile.id`).
    func showBackups(selecting id: SnapshotFile.ID? = nil) {
        let window = backupsWindow ?? makeWindow(
            BackupsWindowContent(model: model, windows: self, restore: restore, history: history),
            title: "Envsurance Backups",
            resizable: true
        )
        if backupsWindow == nil {
            // Room for the two pages of a file's history. The size the user gave it last takes over from this one.
            window.setContentSize(NSSize(width: 1080, height: 680))
            window.center()
            window.setFrameAutosaveName("Backups")
        }
        backupsWindow = window
        if let places = model.restorePlaces {
            restore.load(places: places, selecting: id)
        }
        if id != nil {
            // A backup was asked for: the list by date shows it.
            history.isShown = false
        }
        present(window)
    }

    private func makeWindow<Content: View>(_ content: Content, title: LocalizedStringResource, resizable: Bool)
        -> NSWindow {
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = resizable ? [.minSize] : [.minSize, .maxSize]
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: title)
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        if resizable {
            style.insert(.resizable)
        }
        window.styleMask = style
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow) {
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate()
        updateDock(closing: nil)
    }

    private func windowWillClose(_ window: NSWindow?) {
        if let window, window === backupsWindow {
            restore.close()
            history.close()
            history.isShown = false
            backupsWindow = nil
        }
        if let window, window === setupWindow {
            setupWindow = nil
        }
        updateDock(closing: window)
    }

    // MARK: The Dock

    /// In the Dock and the app switcher while any window of the app is open or in the Dock, in the menu bar
    /// only otherwise. Panels, alerts and the menu do not count.
    private func updateDock(closing: NSWindow?) {
        let app = NSApplication.shared
        let isOpen = app.windows.contains { window in
            window !== closing
                && !(window is NSPanel)
                && window.styleMask.contains(.titled)
                && (window.isVisible || window.isMiniaturized)
        }
        let policy: NSApplication.ActivationPolicy = isOpen ? .regular : .accessory
        guard app.activationPolicy() != policy else {
            return
        }
        app.setActivationPolicy(policy)
        if isOpen {
            app.activate()
        }
    }
}
