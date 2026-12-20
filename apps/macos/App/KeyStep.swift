// apps/macos/App/KeyStep.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import SwiftUI

/// Step 6: the key. Envsurance makes a post-quantum key, the user saves it and pastes it back, and the app
/// keeps only its public half. A user who already has a key pastes that one instead. Once the key is confirmed, a
/// passkey can seal it, so the backups open with Touch ID or a security key too.
struct KeyStep: View {
    @Bindable var setup: SetupModel
    @Environment(\.authorizationController) private var authorizationController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                StepHeading(
                    title: "Save your key",
                    detail: """
                        This key opens your backups. Envsurance never keeps it where it can be read, so put it \
                        in your password manager now.
                        """
                )
                Label("Post quantum: ML-KEM-768 with X25519", systemImage: "lock.shield")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.brand.opacity(0.12)))
                if setup.usesOwnKey {
                    ownKey
                } else {
                    newKey
                }
                if let problem = setup.keyProblem {
                    ProblemText(problem)
                }
                if let note = setup.keyNote {
                    Label {
                        Text(note)
                    } icon: {
                        Image(systemName: setup.keyIsConfirmed ? "checkmark.circle.fill" : "info.circle")
                            .foregroundStyle(setup.keyIsConfirmed ? Theme.brand : Color.secondary)
                    }
                }
                if setup.keyIsConfirmed {
                    Divider()
                    PasskeysPanel(
                        shelf: setup.passkeys,
                        blocked: setup.passkeyBlock,
                        add: {
                            Task {
                                await setup.addPasskey(using: authorizationController)
                            }
                        },
                        remove: { slot in
                            setup.removePasskey(slot)
                        }
                    )
                }
            }
            .padding(32)
        }
        .task {
            await setup.makeKeyIfNeeded()
        }
    }

    @ViewBuilder
    private var newKey: some View {
        if let key = setup.key {
            Text(verbatim: key.identity)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
                .accessibilityLabel(Text("Your key"))
            HStack(spacing: 12) {
                Button("Copy Key") {
                    setup.copyKey()
                }
                .buttonStyle(.borderedProminent)
                Button("Save Policy PDF…") {
                    setup.savePolicy(destination: destinationText)
                }
            }
            Text("Your policy is a one page PDF with your key and how to restore. Print it or keep it offline.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if let note = setup.policyNote {
                Text(note)
                    .font(.callout)
            }
            if !setup.keyIsConfirmed {
                Text("Paste your key back to confirm you saved it")
                    .font(.headline)
                HStack {
                    SecureField("Your key", text: $setup.confirmation)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            setup.checkConfirmation()
                        }
                        .onChange(of: setup.confirmation) {
                            setup.checkConfirmation()
                        }
                    Button("Paste") {
                        setup.pasteConfirmation()
                    }
                }
                Button("Already have a key?") {
                    setup.usesOwnKey = true
                }
                .buttonStyle(.link)
            }
        } else if setup.isMakingKey {
            ProgressView("Making your key…")
        } else if setup.keyProblem != nil {
            Button("Try Again") {
                Task {
                    await setup.makeKeyIfNeeded()
                }
            }
        }
    }

    @ViewBuilder
    private var ownKey: some View {
        if !setup.keyIsConfirmed {
            Text("Paste the key you keep in your password manager. Envsurance keeps only its public half.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                SecureField("AGE-SECRET-KEY-PQ-1…", text: $setup.ownKey)
                    .textFieldStyle(.roundedBorder)
                Button("Use This Key") {
                    Task {
                        await setup.useOwnKey()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(setup.ownKey.isEmpty)
            }
            Button("Make a new key instead") {
                setup.usesOwnKey = false
                Task {
                    await setup.makeKeyIfNeeded()
                }
            }
            .buttonStyle(.link)
        }
    }

    /// Where the backups go, for the policy.
    private var destinationText: String {
        guard let destination = setup.editor.destination else {
            return String(localized: "the folder you chose")
        }
        let parts = [Home.display(destination.folder.path), Destination.appFolderName, destination.macFolderName]
        return parts.joined(separator: "/")
    }
}
