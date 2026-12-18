// apps/macos/App/EnvsuranceApp.swift (envsurance)
import SwiftUI

/// Envsurance lives in the menu bar, and in the Dock only while one of its windows is open. Setup opens by itself
/// until it has finished, Backups opens from the menu or when the app is opened again, and the Settings window
/// changes what setup chose.
@main
struct EnvsuranceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environment(delegate.model)
                .environment(delegate.windows)
        } label: {
            Image("MenuBarMark")
                .accessibilityLabel(Text("Envsurance"))
        }
        .menuBarExtraStyle(.menu)
        Settings {
            SettingsView()
                .environment(delegate.model)
                .environment(delegate.windows)
        }
    }
}
