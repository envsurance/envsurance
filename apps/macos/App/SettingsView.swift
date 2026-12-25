// apps/macos/App/SettingsView.swift (envsurance)
import SwiftUI

/// The Settings window: setup's steps 2 to 5 as tabs, the key and its passkeys, Backups, and the switches. Every
/// change is saved at once.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var editor: PlanEditor?
    @State private var restore: RestoreModel?
    @State private var history = HistoryModel()

    var body: some View {
        Group {
            if let editor, let restore {
                TabView {
                    FoldersStep(editor: editor)
                        .tabItem { Label("Folders", systemImage: "folder") }
                    WhatStep(editor: editor)
                        .tabItem { Label("What to Back Up", systemImage: "checklist") }
                    LeaveOutStep(editor: editor)
                        .tabItem { Label("Leave Out", systemImage: "minus.circle") }
                    WhereWhenStep(editor: editor)
                        .tabItem { Label("Where and When", systemImage: "externaldrive") }
                    KeySettings()
                        .tabItem { Label("Key", systemImage: "key") }
                    BackupsView(restore: restore, history: history)
                        .tabItem { Label("Backups", systemImage: "clock.arrow.circlepath") }
                    GeneralSettings()
                        .tabItem { Label("General", systemImage: "gearshape") }
                }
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
        .frame(width: 880, height: 600)
        .tint(Theme.brand)
        .onAppear {
            let fresh = PlanEditor(settings: model.settings)
            editor = fresh
            fresh.startScan()
            if restore == nil {
                restore = RestoreModel(model: model)
            }
        }
        .onDisappear {
            restore?.close()
            history.close()
        }
    }
}
