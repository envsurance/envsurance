// App/MenuContent.swift (envsurance)
import AppKit
import EnvsuranceCore
import SwiftUI

/// The menu under the menu bar icon. Setup and backups arrive in later waves.
struct MenuContent: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Text("Not set up yet")
        Divider()
        Button("Support Envsurance") {
            openURL(Links.support)
        }
        Button("About Envsurance") {
            NSApplication.shared.activate()
            NSApplication.shared.orderFrontStandardAboutPanel(nil)
        }
        Divider()
        Button("Quit Envsurance") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
