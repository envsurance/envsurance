// apps/macos/App/OtherPasskeys.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The passkeys in the backup folder that seal another key, such as one the user has reset or another Mac's: which key
/// each one is for, and a button that removes it. Removing asks first.
struct OtherPasskeys: View {
    let slots: [KeySlot]
    let remove: (KeySlot) -> Void

    @State private var removing: KeySlot?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Passkeys for other keys")
                .font(.headline)
            Text("""
                Each opens only the backups saved with its own key, such as the ones from before a reset or another \
                Mac's.
                """)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(slots) { slot in
                PasskeyRow(slot: slot) {
                    removing = slot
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
        } message: { slot in
            Text("""
                It no longer opens the backups saved with \(KeySlot.suggestedName(recipient: slot.recipient)). That \
                key still does, so make sure you have it. The passkey stays in your passkey app or on your security \
                key until you delete it there.
                """)
        }
    }
}
