// apps/macos/App/KeyRow.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The key this Mac's backups use now, by its name, with the button that resets it.
struct KeyRow: View {
    let recipient: String
    /// The key in use before this one, when the user has reset it.
    let before: EarlierKey?
    let canReset: Bool
    let reset: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "key.fill")
                .foregroundStyle(Theme.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: KeySlot.suggestedName(recipient: recipient))
                    .fontWeight(.medium)
                    .textSelection(.enabled)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Reset Key…", action: reset)
                .disabled(!canReset)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }

    private var detail: LocalizedStringResource {
        guard let before else {
            return "The name of your key, here, on your policy and in passkey apps."
        }
        let since = before.until.formatted(date: .abbreviated, time: .shortened)
        return "In use since \(since). Earlier backups open with \(before.name)."
    }
}
