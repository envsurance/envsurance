// apps/macos/App/PasskeysPanel.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The passkeys of the user's key, in setup's key step, under Key in Settings and at the end of Reset Key: what a
/// passkey does, the ones added, and the button that adds one. Removing asks first.
struct PasskeysPanel: View {
    let shelf: PasskeyShelf
    /// Why a passkey can't be added here, or nil when one can.
    let blocked: LocalizedStringResource?
    /// Whether the button that adds one shows. It steps aside while the caller asks for the key.
    var offersAdd = true
    /// Whether the passkeys of other keys are counted here. A caller that lists them turns it off.
    var countsOthers = true
    let add: () -> Void
    let remove: (KeySlot) -> Void

    @State private var removing: KeySlot?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Passkeys")
                .font(.headline)
            Text("""
                A passkey opens your backups with Touch ID, your Mac's password or a security key, on this Mac or a \
                new one. Envsurance seals a copy of your key that only that passkey opens, and keeps it in your \
                backup folder. Your key still opens everything on its own.
                """)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(shelf.slots) { slot in
                PasskeyRow(slot: slot) {
                    removing = slot
                }
            }
            if let blocked {
                Label {
                    Text(blocked)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "info.circle")
                }
                .foregroundStyle(.secondary)
            } else if offersAdd {
                HStack(spacing: 12) {
                    Button("Add Passkey…", action: add)
                        .mainButton()
                        .disabled(shelf.isWorking)
                    if shelf.isWorking {
                        ProgressView()
                            .controlSize(.small)
                        Text("Waiting for macOS…")
                            .foregroundStyle(.secondary)
                    }
                }
                Text("macOS asks twice: once to make the passkey, and once to check that it opens your key.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(protection)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if countsOthers, !shelf.others.isEmpty {
                Text("""
                    Also in your backup folder: ^[\(shelf.others.count) passkey](inflect: true) for other keys. Each \
                    opens only the backups saved with its own key. The same passkey app or security key can hold one \
                    for this key too.
                    """)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if shelf.unreadable > 0 {
                Text("^[\(shelf.unreadable) passkey file](inflect: true) in your backup folder couldn't be read.")
                    .font(.callout)
            }
            if shelf.laterVersion > 0 {
                Text("^[\(shelf.laterVersion) passkey](inflect: true) came from a newer Envsurance. Update this copy.")
                    .font(.callout)
            }
            if let problem = shelf.problem {
                ProblemText(problem)
            }
            if let note = shelf.note {
                Label {
                    Text(note)
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.brand)
                }
            }
        }
        .alert(
            "Remove this passkey?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { slot in
            Button("Remove", role: .destructive) {
                remove(slot)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("""
                Its slot in your backup folder is deleted, so it no longer opens your backups. The passkey stays in \
                your passkey app or on your security key until you delete it there.
                """)
        }
    }

    /// What protects each kind of passkey, and from which macOS a security key works.
    private var protection: LocalizedStringResource {
        if PasskeySupport.securityKeys {
            return """
                A passkey syncs through iCloud Keychain or your passkey app, and Apple documents no post quantum \
                protection for that sync. A security key keeps its secret on the key.
                """
        }
        return """
            A passkey syncs through iCloud Keychain or your passkey app, and Apple documents no post quantum \
            protection for that sync. A security key keeps its secret on the key, and works here from macOS 26.4.
            """
    }
}
