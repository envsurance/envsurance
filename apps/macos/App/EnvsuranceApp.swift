// apps/macos/App/EnvsuranceApp.swift (envsurance)
import SwiftUI

/// Envsurance lives in the menu bar, and in the Dock only while one of its windows is open. Setup opens by itself until
/// it has finished. From then on there is one window, for the backups and the settings, which `WindowRouter` makes: a
/// scene of SwiftUI's opens from its views only, and the Dock and Finder open the app through its delegate.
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
        // Nothing opens this scene: the command below takes the place of its menu item, and leads to the one window. It
        // is here because macOS quits an app that has a menu bar icon and nothing else once the user removes the icon,
        // and the backups would stop with it. Where macOS shows it all the same, it holds what the window holds.
        Settings {
            MainWindowContent(model: delegate.model, windows: delegate.windows)
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    delegate.windows.showSettings()
                }
                .keyboardShortcut(",")
            }
        }
    }
}
