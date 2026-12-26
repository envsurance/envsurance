// apps/macos/App/History/HistoryUnlock.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Opens all of a Mac's backups at once with the user's key or a passkey, to show how each file changed.
struct HistoryUnlock: View {
    @Bindable var history: HistoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepHeading(
                title: "See how each file changed",
                detail: """
                    Paste the key you saved in your password manager, or use a passkey you added. Envsurance then \
                    opens all of these backups and shows each file's versions side by side, like the pages of a book.
                    """
            )
            KeyFields(
                prompt: history.prompt,
                title: "Open Backups",
                isOpening: history.stage != .locked,
                open: history.open,
                openWithPasskey: history.openWithPasskey,
                status: {
                    if case .opening(let done, let all) = history.stage {
                        ProgressView(value: Double(done), total: Double(max(all, 1)))
                            .frame(width: 140)
                        Text("Opened \(done) of ^[\(all) backup](inflect: true)")
                            .foregroundStyle(.secondary)
                    }
                }
            )
            Label {
                Text("""
                    Nothing on this Mac changes, and nothing is written to disk: the versions stay in memory until you \
                    close this window. Envsurance keeps no copy of your key.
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
}
