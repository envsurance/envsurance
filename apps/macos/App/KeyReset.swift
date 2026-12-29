// apps/macos/App/KeyReset.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import Foundation
import Observation
import SwiftUI

/// Reset Key, from the warning to the first backup with the new key. The key in use stays the one in use until that
/// backup is saved. The new key is held here only, and gone when the sheet closes.
@Observable
final class KeyReset: Identifiable {
    /// Where the reset is.
    enum Stage: Equatable {
        /// The user reads what a reset means. Nothing is made yet.
        case warning
        /// The new key is there, for the user to save and paste back.
        case newKey
        /// The first backup with the new key is being saved.
        case saving
        /// The new key is in use, with a backup of this many files.
        case done(files: Int)
    }

    private(set) var stage: Stage = .warning
    let newKey = NewKey()
    /// The passkeys of the new key.
    let passkeys = PasskeyShelf()
    /// Why the first backup with the new key wasn't saved. The key in use is still the one from before then.
    private(set) var problem: LocalizedStringResource?
    /// The name of the key the reset replaces, which opens the backups up to now.
    let nameBefore: String

    private let model: AppModel

    /// A reset of the key the app uses. Nil when it has none.
    init?(model: AppModel) {
        guard let recipient = model.settings.recipient else {
            return nil
        }
        self.model = model
        nameBefore = KeySlot.suggestedName(recipient: recipient)
    }

    /// Where backups go, for the policy of the new key.
    var destination: Destination? {
        model.settings.destination
    }

    /// Whether the new key can be put to use: the user has pasted it back, and no backup is running.
    var canUseKey: Bool {
        stage == .newKey && newKey.isConfirmed && !model.backup.isRunning
    }

    /// Whether the new key only waits for a backup that is running with the key from before.
    var waitsForBackup: Bool {
        stage == .newKey && newKey.isConfirmed && model.backup.isRunning
    }

    /// Goes on from the warning to a new key.
    func makeKey() async {
        stage = .newKey
        await newKey.makeIfNeeded()
    }

    /// Saves a backup with the new key, and puts the key to use once it is saved.
    func useKey() async {
        guard canUseKey, let key = newKey.key else {
            return
        }
        stage = .saving
        problem = nil
        do {
            let record = try await model.resetKey(to: key.recipient)
            passkeys.load(backupFolder: destination?.folder, recipient: key.recipient)
            stage = .done(files: record.files)
        } catch {
            problem = ErrorText.of(error)
            stage = .newKey
        }
    }

    /// Adds a passkey that seals the new key, with its slot in the backup folder.
    func addPasskey(using controller: AuthorizationController) async {
        guard let key = newKey.key, let folder = destination?.folder else {
            return
        }
        await passkeys.add(identity: key.identity, recipient: key.recipient, backupFolder: folder, using: controller)
    }

    func removePasskey(_ slot: KeySlot) {
        guard let folder = destination?.folder else {
            return
        }
        passkeys.remove(slot, backupFolder: folder)
    }
}
