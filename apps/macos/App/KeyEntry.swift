// apps/macos/App/KeyEntry.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// Opens the chosen backup with the user's key, or with a passkey that has a slot in the backup folder. Nothing on
/// this Mac changes until the user chooses what to restore, and the key is let go as soon as the backup is open.
struct KeyEntry: View {
    @Environment(AppModel.self) private var model
    @Bindable var restore: RestoreModel
    let snapshot: SnapshotFile

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepHeading(title: "Open this backup", detail: detail)
            KeyFields(
                prompt: restore.prompt,
                title: "Open Backup",
                isOpening: restore.stage == .opening,
                open: {
                    Task {
                        await restore.open()
                    }
                },
                openWithPasskey: { controller in
                    Task {
                        await restore.openWithPasskey(using: controller)
                    }
                },
                status: {
                    ProgressView()
                        .controlSize(.small)
                    Text("Opening…")
                        .foregroundStyle(.secondary)
                }
            )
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

    /// What opens the backup: the key, or for one from before a reset, the key of its time by its name.
    private var detail: LocalizedStringResource {
        guard let earlier = model.settings.earlierKey(for: snapshot) else {
            return """
                Saved \(saved) on \(snapshot.mac). Paste the key you saved in your password manager, or use \
                a passkey you added, to see the files it holds.
                """
        }
        let reset = earlier.until.formatted(date: .long, time: .omitted)
        return """
            Saved \(saved) on \(snapshot.mac), before you reset your key on \(reset). It opens with the key you had \
            then, \(earlier.name), or a passkey you added for that one.
            """
    }

    /// When the backup was saved, in words.
    private var saved: String {
        snapshot.date.formatted(.dateTime.year().month(.wide).day().hour().minute())
    }
}
