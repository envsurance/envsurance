// apps/macos/App/MainView.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// What Envsurance's window shows under its row of panes: Backups, the choices setup made, the key, or the switches.
/// Every change is saved at once.
struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowRouter.self) private var windows
    @State private var editor: PlanEditor?

    /// How wide the settings get: their lines stay easy to read in a window made wide for the backups.
    private static let settingsWidth: CGFloat = 920

    var body: some View {
        Group {
            if let editor {
                pane(editor)
                    .onChange(of: editor.choices) {
                        model.apply(editor)
                    }
                    .onChange(of: model.settings.leftOut) {
                        // A project left out from the menu or a notification while this window is open.
                        if editor.leftOut != model.settings.leftOut {
                            editor.leftOut = model.settings.leftOut
                        }
                    }
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 880, maxWidth: .infinity, minHeight: 600, maxHeight: .infinity, alignment: .top)
        .tint(Theme.brand)
        .onAppear {
            guard editor == nil else {
                return
            }
            let fresh = PlanEditor(settings: model.settings)
            editor = fresh
            fresh.startScan()
        }
    }

    private func pane(_ editor: PlanEditor) -> some View {
        Group {
            switch windows.pane {
            case .backups:
                BackupsView(restore: windows.restore, history: windows.history)
            case .folders:
                FoldersStep(editor: editor)
            case .what:
                WhatStep(editor: editor)
            case .leaveOut:
                LeaveOutStep(editor: editor)
            case .whereWhen:
                WhereWhenStep(editor: editor)
            case .key:
                KeySettings()
            case .general:
                GeneralSettings()
            }
        }
        .frame(
            maxWidth: windows.pane == .backups ? .infinity : Self.settingsWidth,
            maxHeight: .infinity,
            alignment: .topLeading
        )
    }
}
