// apps/macos/App/PasskeyAdding.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import Foundation
import SwiftUI

/// The passkeys' slots in a backup folder, read, added and removed through the folder's bookmark. Adding makes the
/// passkey, seals the key into a slot with the secret a sign-in with it gave, checks that the slot opens with that
/// secret, and only then saves it. Setup's key step, Key in Settings and Reset Key all add through here.
enum PasskeyAdding {
    /// Adds a passkey for `identity`, the key whose public half is `recipient`, and saves its slot in
    /// `backupFolder`. Returns the slot. The passkeys of other keys don't stand in its way: the app or security key
    /// that holds one for a key from before a reset makes another for this one.
    static func add(
        identity: String,
        recipient: String,
        backupFolder: PickedFolder,
        using controller: AuthorizationController
    ) async throws -> KeySlot {
        let existing = try slots(in: backupFolder).slots(of: recipient)
        let salt = Passkeys.random(bytes: KeySlot.saltSize)
        let name = KeySlot.suggestedName(recipient: recipient)
        let made = try await Passkeys.make(
            name: name,
            salt: salt,
            excluded: existing.map(\.credentialID),
            using: controller
        )
        // Whole seconds, the precision the slot's file keeps.
        let added = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let slot = try KeySlot.seal(
            identity: identity,
            recipient: recipient,
            secret: made.secret,
            credentialID: made.credentialID,
            salt: salt,
            authenticator: made.authenticator,
            name: name,
            added: added
        )
        // A slot that does not give the key back with the same secret is never saved.
        guard try slot.open(with: made.secret) == identity else {
            throw KeySlotError.wrongPasskey
        }
        try inside(backupFolder) { picked in
            _ = try KeySlotStore.save(slot, in: picked)
        }
        return slot
    }

    /// The slots in `backupFolder`, of every key.
    static func slots(in backupFolder: PickedFolder) throws -> KeySlotStore.Listing {
        try inside(backupFolder) { picked in
            KeySlotStore.list(in: picked)
        }
    }

    /// Removes `slot` from `backupFolder`. The passkey itself stays in the user's passkey app or on their security
    /// key until they delete it there.
    static func remove(_ slot: KeySlot, from backupFolder: PickedFolder) throws {
        try inside(backupFolder) { picked in
            try KeySlotStore.remove(slot, in: picked)
        }
    }

    /// Runs `work` with the location of `folder`, its security scope open for as long as `work` runs.
    private static func inside<Result>(_ folder: PickedFolder, _ work: (URL) throws -> Result) throws -> Result {
        let access = try FolderAccess.open([folder])
        defer { access.close() }
        guard let picked = access.url(for: folder.id) else {
            throw AppProblem.folderGone(folder.path)
        }
        return try work(picked)
    }
}
