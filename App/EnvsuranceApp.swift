// App/EnvsuranceApp.swift (envsurance)
import SwiftUI

/// Envsurance lives in the menu bar: no Dock icon and no main window.
@main
struct EnvsuranceApp: App {
    var body: some Scene {
        MenuBarExtra("Envsurance", systemImage: "checkmark.shield") {
            MenuContent()
        }
    }
}
