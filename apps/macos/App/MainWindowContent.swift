// apps/macos/App/MainWindowContent.swift (envsurance)
import SwiftUI

/// What Envsurance's window holds: its panes, with the app's state.
struct MainWindowContent: View {
    let model: AppModel
    let windows: WindowRouter

    var body: some View {
        MainView()
            .environment(model)
            .environment(windows)
    }
}
