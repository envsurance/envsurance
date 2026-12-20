// apps/macos/App/PasskeyRow.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One passkey that opens the backups: its name, as the user's passkey app shows it, what kind it is and when it was
/// added, with a button to remove it.
struct PasskeyRow: View {
    let slot: KeySlot
    let remove: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: slot.authenticator == .securityKey ? "key.fill" : "person.badge.key.fill")
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: slot.name)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Remove…", action: remove)
                .accessibilityLabel(Text("Remove \(slot.name)"))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }

    /// What kind of passkey it is, and when it was added.
    private var detail: LocalizedStringResource {
        let added = slot.added.formatted(date: .abbreviated, time: .omitted)
        switch slot.authenticator {
        case .passkey:
            return "Passkey, added \(added)"
        case .securityKey:
            return "Security key, added \(added)"
        }
    }
}
