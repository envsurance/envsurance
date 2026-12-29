// apps/macos/App/KeySettings.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import SwiftUI

/// Key in Settings: the user's key by its name, with the button that resets it, its passkeys, and the passkeys of other
/// keys in the backup folder. Adding a passkey takes the key once, since Envsurance doesn't keep it: the user pastes
/// it, the new passkey seals it, and the field empties.
struct KeySettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.authorizationController) private var authorizationController
    @State private var shelf = PasskeyShelf()
    @State private var asksForKey = false
    @State private var typed = ""
    /// The reset whose sheet is open.
    @State private var reset: KeyReset?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                StepHeading(
                    title: "Key",
                    detail: """
                        Your key opens your backups, and Envsurance keeps only its public half. A passkey you add \
                        here opens them too.
                        """
                )
                if let recipient = model.settings.recipient {
                    KeyRow(
                        recipient: recipient,
                        before: model.settings.earlierKeys.last,
                        canReset: model.canResetKey,
                        reset: startReset
                    )
                }
                PasskeysPanel(
                    shelf: shelf,
                    blocked: blocked,
                    offersAdd: !asksForKey,
                    countsOthers: false,
                    add: { asksForKey = true },
                    remove: remove
                )
                if asksForKey, blocked == nil {
                    keyField
                }
                if !shelf.others.isEmpty {
                    Divider()
                    OtherPasskeys(slots: shelf.others, remove: remove)
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            load()
        }
        .onChange(of: model.settings.destination) {
            load()
        }
        .onChange(of: model.settings.recipient) {
            load()
        }
        .sheet(item: $reset, onDismiss: load) { reset in
            ResetKeySheet(reset: reset, hadPasskeys: !shelf.slots.isEmpty)
        }
    }

    private var keyField: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Paste your key, so the new passkey can seal it")
                .font(.headline)
            HStack {
                SecureField("AGE-SECRET-KEY-PQ-1…", text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel(Text("Your key"))
                    .onSubmit {
                        addPasskey()
                    }
                Button("Paste") {
                    typed = Clipboard.text ?? ""
                }
            }
            HStack(spacing: 12) {
                Button("Add Passkey") {
                    addPasskey()
                }
                .mainButton()
                .disabled(typed.isEmpty || shelf.isWorking)
                Button("Cancel") {
                    typed = ""
                    asksForKey = false
                }
            }
            Text("Envsurance uses your key for this passkey only and keeps no copy of it apart from the sealed one.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    /// Why a passkey can't be added here, or nil when one can.
    private var blocked: LocalizedStringResource? {
        if let block = PasskeySupport.block {
            return block
        }
        if model.settings.destination == nil || model.settings.recipient == nil {
            return "Finish setup first: a passkey needs your key and your backup folder."
        }
        return nil
    }

    private func load() {
        shelf.load(backupFolder: model.settings.destination?.folder, recipient: model.settings.recipient)
    }

    /// Opens Reset Key, and forgets a key typed for a passkey: it is about to be the key from before.
    private func startReset() {
        typed = ""
        asksForKey = false
        reset = KeyReset(model: model)
    }

    private func addPasskey() {
        guard let recipient = model.settings.recipient, let folder = model.settings.destination?.folder else {
            return
        }
        let key = typed
        Task {
            let added = await shelf.add(
                typed: key,
                recipient: recipient,
                backupFolder: folder,
                using: authorizationController
            )
            if added {
                typed = ""
                asksForKey = false
            }
        }
    }

    private func remove(_ slot: KeySlot) {
        guard let folder = model.settings.destination?.folder else {
            return
        }
        shelf.remove(slot, backupFolder: folder)
    }
}
