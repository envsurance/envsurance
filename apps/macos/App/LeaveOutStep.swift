// apps/macos/App/LeaveOutStep.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Step 4: everything that will be backed up, as a tree, where any project, folder or file can be unticked.
struct LeaveOutStep: View {
    @Bindable var editor: PlanEditor
    @State private var isEditingSkips = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeading(
                title: "Leave anything out?",
                detail: "This is everything Envsurance will back up. Untick a project, folder or file to leave it out."
            )
            if let plan = editor.plan {
                List(plan.nodes, children: \.outlineChildren) { node in
                    PlanRow(node: node) {
                        editor.toggle(node)
                    }
                }
                .listStyle(.bordered)
            } else if let problem = editor.problem {
                ProblemText(problem)
                Spacer()
            } else {
                ProgressView("Looking for files…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Always skipped: node_modules, .git, build output and templates like .env.example.")
                    if !editor.selection.skips.isEmpty {
                        Text("Also skipped: \(editor.selection.skips.joined(separator: ", "))")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Edit…") {
                    isEditingSkips = true
                }
            }
            .font(.callout)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
        }
        .padding(32)
        .sheet(isPresented: $isEditingSkips) {
            SkipsSheet(editor: editor)
        }
    }
}
