// apps/macos/App/ResetKeySheet.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import SwiftUI

/// Reset Key, over the window: first the warning that the backups up to now don't open with the new key, then the new
/// key for the user to save, then that it is in use, with a passkey for it if they like.
struct ResetKeySheet: View {
    let reset: KeyReset
    /// Whether the key from before has passkeys, which stay with it.
    let hadPasskeys: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.authorizationController) private var authorizationController

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
                .padding(28)
                .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            buttons
                .controlSize(.large)
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
        }
        .frame(width: 640)
        .tint(Theme.brand)
    }

    @ViewBuilder
    private var content: some View {
        switch reset.stage {
        case .warning:
            warning
        case .newKey, .saving:
            VStack(alignment: .leading, spacing: 18) {
                StepHeading(
                    title: "Save your new key",
                    detail: """
                        Put it in your password manager, beside the one you have now. Nothing changes until you choose \
                        Use This Key.
                        """
                )
                NewKeyFields(newKey: reset.newKey, destination: reset.destination)
                if let problem = reset.problem {
                    ProblemText(problem)
                }
            }
        case .done(let files):
            done(files: files)
        }
    }

    private var warning: some View {
        HStack(alignment: .top, spacing: 18) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 14) {
                StepHeading(
                    title: "Reset your key?",
                    detail: "The backups you have now can't be restored with the new key."
                )
                Text("""
                    They stay in your backup folder and open with the key you have now, \(reset.nameBefore). \
                    Keep that key for as long as you may want something back from them. Whoever else has it can open \
                    them too.
                    """)
                if hadPasskeys {
                    Text("""
                        The passkeys you added open those backups only. At the end you can add one for the new key, in \
                        the same passkey app or on the same security key.
                        """)
                }
                Text("""
                    Every backup from the reset on opens with the new key only. Envsurance saves the first one as soon \
                    as you have saved the key.
                    """)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func done(files: Int) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(Theme.brand)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your new key is in use")
                        .font(.system(size: 24, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text("Envsurance saved a backup of ^[\(files) file](inflect: true) with it.")
                    Text("Earlier backups still open with \(reset.nameBefore), so keep that key too.")
                }
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            PasskeysPanel(
                shelf: reset.passkeys,
                blocked: PasskeySupport.block,
                add: {
                    Task {
                        await reset.addPasskey(using: authorizationController)
                    }
                },
                remove: { slot in
                    reset.removePasskey(slot)
                }
            )
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            switch reset.stage {
            case .warning:
                Spacer()
                cancel
                Button("Make a New Key") {
                    Task {
                        await reset.makeKey()
                    }
                }
                .mainButton()
            case .newKey, .saving:
                if reset.stage == .saving {
                    ProgressView()
                        .controlSize(.small)
                    Text("Saving a backup with your new key…")
                        .foregroundStyle(.secondary)
                } else if reset.waitsForBackup {
                    Text("Waiting for the backup that is running.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                cancel
                    .disabled(reset.stage == .saving)
                Button("Use This Key") {
                    Task {
                        await reset.useKey()
                    }
                }
                .mainButton()
                .keyboardShortcut(.defaultAction)
                .disabled(!reset.canUseKey)
            case .done:
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .mainButton()
                .keyboardShortcut(.defaultAction)
                .disabled(reset.passkeys.isWorking)
            }
        }
    }

    private var cancel: some View {
        Button("Cancel") {
            dismiss()
        }
        .keyboardShortcut(.cancelAction)
    }
}
