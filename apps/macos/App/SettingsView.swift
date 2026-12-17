// apps/macos/App/SettingsView.swift (envsurance)
import SwiftUI

/// The Settings window: setup's steps 2 to 5 as tabs, and the two switches. Every change is saved at once.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var editor: PlanEditor?

    var body: some View {
        Group {
            if let editor {
                TabView {
                    FoldersStep(editor: editor)
                        .tabItem { Label("Folders", systemImage: "folder") }
                    WhatStep(editor: editor)
                        .tabItem { Label("What to Back Up", systemImage: "checklist") }
                    LeaveOutStep(editor: editor)
                        .tabItem { Label("Leave Out", systemImage: "minus.circle") }
                    WhereWhenStep(editor: editor)
                        .tabItem { Label("Where and When", systemImage: "externaldrive") }
                    GeneralSettings()
                        .tabItem { Label("General", systemImage: "gearshape") }
                }
                .onChange(of: editor.choices) {
                    model.apply(editor)
                }
            } else {
                ProgressView()
            }
        }
        .frame(width: 780, height: 580)
        .tint(Theme.brand)
        .onAppear {
            let fresh = PlanEditor(settings: model.settings)
            editor = fresh
            fresh.startScan()
        }
    }
}
