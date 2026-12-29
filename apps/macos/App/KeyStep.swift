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
                    NewKeyFields(newKey: setup.newKey, destination: setup.editor.destination)
                    if setup.newKey.key != nil, !setup.keyIsConfirmed {
                        Button("Already have a key?") {
                            setup.usesOwnKey = true
                        }
                        .buttonStyle(.link)
                    }
                }
                if let problem = setup.keyProblem {
                    ProblemText(problem)
                }
                if let note = setup.keyNote {
                    Label {
                        Text(note)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.brand)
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
                .mainButton()
                .disabled(setup.ownKey.isEmpty)
            }
            Button("Make a new key instead") {
                Task {
                    await setup.makeNewKeyInstead()
                }
            }
            .buttonStyle(.link)
        }
    }
}
