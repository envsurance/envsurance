// apps/macos/App/SetupView.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The setup window: the steps on the left, the current step, and a footer that sums up the step and moves on
/// once the step has what it needs. A Mac that had Envsurance before can start from a backup instead.
struct SetupView: View {
    /// Closes the window, once setup has finished.
    let close: () -> Void

    @Environment(AppModel.self) private var model
    @State private var setup = SetupModel()

    var body: some View {
        HStack(spacing: 0) {
            SetupSidebar(current: setup.step)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                if let problem = model.settingsProblem {
                    ProblemText(problem)
                        .padding(.horizontal, 32)
                        .padding(.top, 16)
                }
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if setup.step != .welcome, setup.step != .allSet {
                    Divider()
                    footer
                }
            }
        }
        .frame(width: 960, height: 640)
        .tint(Theme.brand)
        .task {
            setup.start(with: model.settings)
        }
        .sheet(isPresented: isRestoring) {
            if let restore = setup.restore {
                WelcomeRestoreView(setup: setup, restore: restore)
            }
        }
    }

    /// Whether setup's restore is open. Closing the sheet ends it.
    private var isRestoring: Binding<Bool> {
        Binding(
            get: { setup.restore != nil },
            set: { open in
                if !open {
                    setup.endRestore()
                }
            }
        )
    }

    @ViewBuilder
    private var content: some View {
        switch setup.step {
        case .welcome:
            WelcomeStep {
                setup.step = .folders
            } restore: {
                setup.startRestore(model: model)
            }
        case .folders:
            FoldersStep(editor: setup.editor)
        case .what:
            WhatStep(editor: setup.editor)
        case .leaveOut:
            LeaveOutStep(editor: setup.editor)
        case .whereWhen:
            WhereWhenStep(editor: setup.editor)
        case .key:
            KeyStep(setup: setup)
        case .allSet:
            AllSetStep(setup: setup, finish: close)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            summary
                .foregroundStyle(.secondary)
            Spacer()
            if let previous = setup.step.previous {
                Button("Back") {
                    setup.step = previous
                }
                .controlSize(.large)
            }
            Button("Continue") {
                if let next = setup.step.next {
                    setup.step = next
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!canContinue)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
    }

    private var editor: PlanEditor {
        setup.editor
    }

    private var summary: Text {
        switch setup.step {
        case .folders:
            if editor.folders.isEmpty {
                return Text("Add a folder to continue")
            }
            guard let projects = editor.projectCount else {
                return Text("Looking for projects…")
            }
            return Text("^[\(projects) project](inflect: true) found")
        case .what:
            guard let files = editor.selectedCount else {
                return Text("Counting files…")
            }
            return Text("^[\(files) file](inflect: true) will be backed up")
        case .leaveOut:
            guard let plan = editor.plan else {
                return Text("Counting files…")
            }
            return Text("""
                ^[\(plan.included.count) file](inflect: true) from ^[\(plan.projectCount) project](inflect: true). \
                ^[\(plan.leftOutCount) file](inflect: true) left out.
                """)
        case .whereWhen:
            guard let destination = editor.destination else {
                return Text("Choose where backups go")
            }
            return Text("Saves to \(Home.display(destination.folder.path))")
        case .key:
            return setup.keyIsConfirmed
                ? Text("Your key is confirmed.")
                : Text("Continue unlocks once your key is confirmed.")
        case .welcome, .allSet:
            return Text(verbatim: "")
        }
    }

    private var canContinue: Bool {
        switch setup.step {
        case .folders:
            return !editor.folders.isEmpty
        case .what:
            return !editor.selection.presetIDs.isEmpty || !editor.selection.patterns.isEmpty
        case .leaveOut:
            return (editor.plan?.included.count ?? 0) > 0
        case .whereWhen:
            return editor.destination != nil
        case .key:
            return setup.keyIsConfirmed
        case .welcome, .allSet:
            return false
        }
    }
}
