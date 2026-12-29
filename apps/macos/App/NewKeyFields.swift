// apps/macos/App/NewKeyFields.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// A new key for the user to save: the key and its name, the buttons that copy it and put it on a policy, and the field
/// they paste it back into. Setup's key step and Reset Key both show it.
struct NewKeyFields: View {
    @Bindable var newKey: NewKey
    /// Where backups go, for the policy.
    let destination: Destination?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let key = newKey.key, let name = newKey.name {
                shown(key, named: name)
                if !newKey.isConfirmed {
                    confirmation
                }
            } else if newKey.isMaking {
                ProgressView("Making your key…")
            } else if newKey.problem != nil {
                Button("Try Again") {
                    Task {
                        await newKey.makeIfNeeded()
                    }
                }
            }
            if let problem = newKey.problem {
                ProblemText(problem)
            }
            if let note = newKey.note {
                Label {
                    Text(note)
                } icon: {
                    Image(systemName: newKey.isConfirmed ? "checkmark.circle.fill" : "info.circle")
                        .foregroundStyle(newKey.isConfirmed ? Theme.brand : Color.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func shown(_ key: AgeKey, named name: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: key.identity)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
                .accessibilityLabel(Text("Your key"))
            Text("Envsurance calls it \(name). Give it that name in your password manager too.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: 12) {
            Button("Copy Key") {
                newKey.copy()
            }
            .mainButton()
            Button("Save Policy PDF…") {
                newKey.savePolicy(for: destination)
            }
        }
        Text("Your policy is a one page PDF with your key and how to restore. Print it or keep it offline.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        if let note = newKey.policyNote {
            Text(note)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var confirmation: some View {
        Text("Paste your key back to confirm you saved it")
            .font(.headline)
        HStack {
            SecureField("Your key", text: $newKey.confirmation)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    newKey.checkConfirmation()
                }
                .onChange(of: newKey.confirmation) {
                    newKey.checkConfirmation()
                }
            Button("Paste") {
                newKey.pasteConfirmation()
            }
        }
    }
}
