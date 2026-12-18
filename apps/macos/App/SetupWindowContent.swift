// apps/macos/App/SetupWindowContent.swift (envsurance)
import SwiftUI

/// What the setup window shows: setup, with the app's state.
struct SetupWindowContent: View {
    let model: AppModel
    let close: () -> Void

    var body: some View {
        SetupView(close: close)
            .environment(model)
    }
}
