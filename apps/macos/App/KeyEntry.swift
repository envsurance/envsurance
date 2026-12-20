// apps/macos/App/KeyEntry.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import SwiftUI

/// Opens the chosen backup with the user's key, or with a passkey that has a slot in the backup folder. Nothing on
/// this Mac changes until the user chooses what to restore, and the key is let go as soon as the backup is open.
struct KeyEntry: View {
    @Bindable var restore: RestoreModel
    let snapshot: SnapshotFile
    @Environment(\.authorizationController) private var authorizationController

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepHeading(
                title: "Open this backup",
                detail: """
                    Saved \(saved) on \(snapshot.mac). Paste the key you saved in your password manager, or use \
                    a passkey you added, to see the files it holds.
                    """
            )
            HStack {
                SecureField("AGE-SECRET-KEY-PQ-1…", text: $restore.key)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(Text("Your key"))
                    .onSubmit {
                        open()
                    }
                Button("Paste") {
                    restore.pasteKey()
                }
            }
            HStack(spacing: 12) {
                Button("Open Backup") {
                    open()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(restore.key.isEmpty || restore.stage == .opening)
                if restore.offersPasskeys {
                    Button("Use a Passkey") {
                        usePasskey()
                    }
                    .controlSize(.large)
                    .disabled(restore.stage == .opening)
                }
                if restore.stage == .opening {
                    ProgressView()
                        .controlSize(.small)
                    Text("Opening…")
                        .foregroundStyle(.secondary)
                }
            }
            if let problem = restore.problem {
                ProblemText(problem)
            }
            Label {
                Text("""
                    Opening a backup changes nothing on this Mac: you choose what to restore next. Envsurance uses \
                    your key for this backup only and keeps no copy of it.
                    """)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.shield")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(32)
    }

    /// When the backup was saved, in words.
    private var saved: String {
        snapshot.date.formatted(.dateTime.year().month(.wide).day().hour().minute())
    }

    private func open() {
        Task {
            await restore.open()
        }
    }

    private func usePasskey() {
        Task {
            await restore.openWithPasskey(using: authorizationController)
        }
    }
}
