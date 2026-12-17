// apps/macos/App/EnvsuranceApp.swift (envsurance)
import SwiftUI

/// Envsurance lives in the menu bar: no Dock icon. Setup opens by itself until it has finished, and the
/// Settings window changes what setup chose.
@main
struct EnvsuranceApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("Envsurance", systemImage: "checkmark.shield") {
            MenuContent()
                .environment(model)
        }
        Window("Set Up Envsurance", id: SetupView.windowID) {
            SetupView()
                .environment(model)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(model.needsSetup ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        Settings {
            SettingsView()
                .environment(model)
        }
    }
}
