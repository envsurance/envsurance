// apps/macos/App/PasskeyShelf.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import Observation
import OSLog
import SwiftUI

/// The passkeys of one key in one backup folder, for setup's key step, Key in Settings and Reset Key: the slots there,
/// adding one, and removing one, also of another key. The key a passkey seals is held by the caller and passed in;
/// nothing here keeps it.
@Observable
final class PasskeyShelf {
    /// The slots of the key, oldest first.
    private(set) var slots: [KeySlot] = []
    /// The slots of other keys, such as one the user has reset or another Mac's, oldest first. Each opens the backups
    /// its key made.
    private(set) var others: [KeySlot] = []
    /// Files in the folder named as slots that Envsurance can't read.
    private(set) var unreadable = 0
    /// Slots a later version of Envsurance wrote, which this one leaves as they are.
    private(set) var laterVersion = 0
    /// Whether a passkey is being added.
    private(set) var isWorking = false
    private(set) var problem: LocalizedStringResource?
    private(set) var note: LocalizedStringResource?

    private let logger = Logger(subsystem: "com.envsurance.app", category: "passkeys")

    private var tool: AgeTool {
        AgeTool(folder: Helpers.folder)
    }

    /// Reads the slots of the key `recipient` in `backupFolder`. Without either, there are none.
    func load(backupFolder: PickedFolder?, recipient: String?) {
        guard let backupFolder, let recipient else {
            slots = []
            others = []
            unreadable = 0
            laterVersion = 0
            return
        }
        do {
            let listing = try PasskeyAdding.slots(in: backupFolder)
            slots = listing.slots(of: recipient)
            others = listing.others(than: recipient)
            unreadable = listing.unreadable
            laterVersion = listing.laterVersion
        } catch {
            problem = ErrorText.of(error)
        }
    }

    /// Adds a passkey for `identity`, the key whose public half is `recipient`, with its slot in `backupFolder`.
    func add(
        identity: String,
        recipient: String,
        backupFolder: PickedFolder,
        using controller: AuthorizationController
    ) async {
        guard !isWorking else {
            return
        }
        isWorking = true
        problem = nil
        note = nil
        defer { isWorking = false }
        do {
            let slot = try await PasskeyAdding.add(
                identity: identity,
                recipient: recipient,
                backupFolder: backupFolder,
                using: controller
            )
            slots.append(slot)
            note = "Passkey added. It opens your backups on this Mac and on a new one."
            logger.notice("Added a passkey's slot")
        } catch PasskeyError.canceled {
            // The user closed macOS's sheet: nothing changed, and there is nothing to say.
        } catch {
            logger.error("A passkey was not added")
            problem = ErrorText.of(error)
        }
    }

    /// Adds a passkey for the key the user typed or pasted, once it proves to be the key whose public half is
    /// `recipient`, the one this Mac's backups use. Says whether the passkey was added.
    func add(
        typed: String,
        recipient: String,
        backupFolder: PickedFolder,
        using controller: AuthorizationController
    ) async -> Bool {
        problem = nil
        note = nil
        guard let identity = AgeFormat.identity(from: typed) else {
            problem = ErrorText.of(AgeFormat.holdsClassicIdentity(typed) ? AgeError.classicKey : AgeError.invalidKey)
            return false
        }
        do {
            guard try await tool.recipient(forPasted: identity) == recipient else {
                throw PasskeyError.otherKey
            }
        } catch {
            problem = ErrorText.of(error)
            return false
        }
        _ = Clipboard.clear(ifHolding: identity)
        let before = slots.count
        await add(identity: identity, recipient: recipient, backupFolder: backupFolder, using: controller)
        return slots.count > before
    }

    /// Removes `slot` from `backupFolder`, so its passkey no longer opens the backups of its key.
    func remove(_ slot: KeySlot, backupFolder: PickedFolder) {
        problem = nil
        note = nil
        do {
            try PasskeyAdding.remove(slot, from: backupFolder)
            slots.removeAll { $0.id == slot.id }
            others.removeAll { $0.id == slot.id }
            note = "Passkey removed from Envsurance. Delete it in your passkey app or from your security key too."
            logger.notice("Removed a passkey's slot")
        } catch {
            problem = ErrorText.of(error)
        }
    }
}
