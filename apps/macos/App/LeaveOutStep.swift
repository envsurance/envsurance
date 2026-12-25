// apps/macos/App/LeaveOutStep.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Step 4: everything that will be backed up, as a tree, where any project, folder or file can be unticked. In
/// Settings, a project or folder that waits for the user is marked, with Include and Leave Out.
struct LeaveOutStep: View {
    @Environment(AppModel.self) private var model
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
                    PlanRow(node: node, waiting: waiting(for: node)) {
                        editor.toggle(node)
                    } decide: { include in
                        if let waiting = waiting(for: node) {
                            Task {
                                await model.decide(groupKey: waiting.group.key, include: include)
                            }
                        }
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
                    Text("""
                        Always skipped: node_modules, .git, build output, templates like .env.example, and the copies \
                        a restore stashes.
                        """)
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

    /// The waiting group a row stands for: a project, a folder right inside the watched folder, or a file right
    /// in it, which waits with the other files there.
    private func waiting(for node: PlanNode) -> WaitingGroup? {
        guard !model.waiting.isEmpty else {
            return nil
        }
        let group: FileGroup
        switch node.kind {
        case .project:
            group = FileGroup(folderID: node.folderID, path: node.path, isProject: true)
        case .folder where node.path.count == 1:
            group = FileGroup(folderID: node.folderID, path: node.path, isProject: false)
        case .file where node.path.count == 1:
            group = FileGroup(folderID: node.folderID, path: [], isProject: false)
        default:
            return nil
        }
        let key = group.key
        return model.waiting.first { $0.group.key == key }
    }
}
