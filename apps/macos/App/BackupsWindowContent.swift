// apps/macos/App/BackupsWindowContent.swift (envsurance)
import SwiftUI

/// What the Backups window shows: Backups, with the app's state.
struct BackupsWindowContent: View {
    let model: AppModel
    let windows: WindowRouter
    let restore: RestoreModel
    let history: HistoryModel

    var body: some View {
        BackupsView(restore: restore, history: history)
            .frame(minWidth: 880, minHeight: 560)
            .environment(model)
            .environment(windows)
    }
}
