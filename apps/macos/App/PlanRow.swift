// apps/macos/App/PlanRow.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One row of the tree under Leave out: its checkbox, its kind, its name, and how many files it backs up. A row
/// that waits for the user is marked New, with Include and Leave Out.
struct PlanRow: View {
    let node: PlanNode
    /// The group the row stands for, when it waits for the user.
    let waiting: WaitingGroup?
    let toggle: () -> Void
    /// The user's answer for a waiting row: true includes it.
    let decide: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: toggle) {
                Image(systemName: checkSymbol)
                    .foregroundStyle(node.state == .leftOut ? Color.secondary : Theme.brand)
            }
            .buttonStyle(.borderless)
            .disabled(node.isLockedByParent)
            .accessibilityLabel(Text(verbatim: node.name))
            .accessibilityValue(Text(stateWords))
            Image(systemName: kindSymbol)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(verbatim: node.name)
                .foregroundStyle(node.state == .leftOut ? Color.secondary : Color.primary)
            if node.isLeftOutItself {
                Text("Left out")
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
            }
            if waiting != nil {
                Text("New, not backed up yet")
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.brand.opacity(0.15)))
                Button("Include") {
                    decide(true)
                }
                .controlSize(.small)
                Button("Leave Out") {
                    decide(false)
                }
                .controlSize(.small)
            }
            Spacer()
            if node.kind != .file {
                Text("^[\(node.files - node.leftOutFiles) file](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var checkSymbol: String {
        switch node.state {
        case .included:
            return "checkmark.square.fill"
        case .mixed:
            return "minus.square.fill"
        case .leftOut:
            return "square"
        }
    }

    private var kindSymbol: String {
        switch node.kind {
        case .watchedFolder:
            return "folder.fill"
        case .project:
            return "shippingbox"
        case .folder:
            return "folder"
        case .file:
            return "doc"
        }
    }

    private var stateWords: LocalizedStringResource {
        switch node.state {
        case .included:
            return "Backed up"
        case .mixed:
            return "Partly left out"
        case .leftOut:
            return "Left out"
        }
    }
}
