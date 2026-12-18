// apps/macos/App/EnvsuranceApp.swift (envsurance)
import SwiftUI

/// Envsurance lives in the menu bar, and in the Dock only while one of its windows is open. Setup opens by itself
/// until it has finished, Backups opens from the menu or when the app is opened again, and the Settings window
/// changes what setup chose.
@main
struct EnvsuranceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // The menu bar's own way of showing a named image, which macOS draws as a template, white or black to
        // match the menu bar. Drawn as a SwiftUI view, the mark did not show in the menu bar (2026-12-18).
        MenuBarExtra("Envsurance", image: "MenuBarMark") {
            MenuContent()
                .environment(delegate.model)
                .environment(delegate.windows)
        }
        .menuBarExtraStyle(.menu)
        Settings {
            SettingsView()
                .environment(delegate.model)
                .environment(delegate.windows)
        }
    }
}
