// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/KeySlotStore.swift (envsurance)
import CryptoKit
import Foundation

/// The passkeys' slots in a backup folder: one JSON file each, in `Envsurance/Passkeys` beside the Macs' folders,
/// so the cloud sync that carries the snapshots carries the slots too, and a new Mac finds them where it finds the
/// backups. Every slot holds the key sealed, so a copy of this folder opens nothing without the passkey.
public enum KeySlotStore {
    /// The folder inside the Envsurance folder that holds the slots.
    public static let folderName = "Passkeys"
    /// The largest file read as a slot: a slot takes about three kilobytes.
    static let largestFile = 16 * 1024
    /// The start of every slot file's name.
    static let filePrefix = "passkey-"
    /// The end of every slot file's name.
    static let fileSuffix = ".json"

    /// What a backup folder's slots folder holds.
    public struct Listing: Sendable, Hashable {
        /// The slots that read, oldest first.
        public let slots: [KeySlot]
        /// Files named as slots that are not slots Envsurance can read.
        public let unreadable: Int
        /// Slots from a later version of Envsurance, which this one leaves as they are.
        public let laterVersion: Int

        /// A folder with no slots.
        public static let empty = Listing(slots: [], unreadable: 0, laterVersion: 0)

        /// The slots of the key whose public half is `recipient`.
        public func slots(of recipient: String) -> [KeySlot] {
            slots.filter { $0.recipient == recipient }
        }

        /// The slots of every other key, such as one the user has reset or another Mac's.
        public func others(than recipient: String) -> [KeySlot] {
            slots.filter { $0.recipient != recipient }
        }
    }

    /// The folder that holds the slots, inside `picked`, the folder the user chose for backups.
    public static func folder(in picked: URL) -> URL {
        picked
            .appending(path: Destination.appFolderName, directoryHint: .isDirectory)
            .appending(path: folderName, directoryHint: .isDirectory)
    }

    /// The name of the file that holds the slot of `credentialID`: `passkey-`, the first 16 hex digits of the id's
    /// SHA-256, and `.json`. The id itself is too long for a file name.
    public static func fileName(for credentialID: Data) -> String {
        let hex = SHA256.hash(data: credentialID).prefix(8).map { String(format: "%02x", $0) }.joined()
        return filePrefix + hex + fileSuffix
    }

    /// The slots in `picked`'s slots folder. A folder that is missing or cannot be read holds none, a hidden file or
    /// one with another name is passed over, and a file named as a slot that does not read is counted, not thrown.
    public static func list(in picked: URL) -> Listing {
        let manager = FileManager.default
        let files: [URL]
        do {
            files = try manager.contentsOfDirectory(
                at: folder(in: picked),
                includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            return .empty
        }
        var slots: [KeySlot] = []
        var unreadable = 0
        var laterVersion = 0
        for file in files {
            let name = file.lastPathComponent
            guard name.hasPrefix(filePrefix), name.hasSuffix(fileSuffix) else {
                continue
            }
            // A file whose kind or size cannot be read is read anyway: KeySlot.read refuses one that is too large.
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile != false, (values?.fileSize ?? 0) <= largestFile else {
                unreadable += 1
                continue
            }
            do {
                slots.append(try KeySlot.read(Data(contentsOf: file)))
            } catch KeySlotError.laterVersion(_) {
                laterVersion += 1
            } catch {
                unreadable += 1
            }
        }
        let ordered = slots.sorted {
            $0.added == $1.added ? $0.credentialID.lexicographicallyPrecedes($1.credentialID) : $0.added < $1.added
        }
        return Listing(slots: ordered, unreadable: unreadable, laterVersion: laterVersion)
    }

    /// Writes `slot` into `picked`'s slots folder, making the folder when it is missing, and returns where it went.
    /// The file is written beside its place with permissions 0600 from the start, then takes its place in one step.
    @discardableResult
    public static func save(_ slot: KeySlot, in picked: URL) throws -> URL {
        let manager = FileManager.default
        let slots = folder(in: picked)
        let target = slots.appending(path: fileName(for: slot.credentialID), directoryHint: .notDirectory)
        let temporary = slots.appending(path: ".passkey-\(UUID().uuidString).writing", directoryHint: .notDirectory)
        let contents = try slot.encoded()
        do {
            try manager.createDirectory(at: slots, withIntermediateDirectories: true)
        } catch {
            throw KeySlotError.notSaved(error.localizedDescription)
        }
        guard manager.createFile(
            atPath: temporary.path(percentEncoded: false),
            contents: contents,
            attributes: [.posixPermissions: 0o600]
        ) else {
            throw KeySlotError.notSaved(slots.path(percentEncoded: false))
        }
        do {
            if manager.fileExists(atPath: target.path(percentEncoded: false)) {
                _ = try manager.replaceItemAt(
                    target,
                    withItemAt: temporary,
                    backupItemName: nil,
                    options: [.usingNewMetadataOnly]
                )
            } else {
                try manager.moveItem(at: temporary, to: target)
            }
        } catch {
            // The temporary copy holds the slot sealed, so a failure to remove it leaves nothing readable behind.
            try? manager.removeItem(at: temporary)
            throw KeySlotError.notSaved(error.localizedDescription)
        }
        return target
    }

    /// Removes `slot`'s file from `picked`'s slots folder. A file that is gone already counts as removed.
    public static func remove(_ slot: KeySlot, in picked: URL) throws {
        let manager = FileManager.default
        let target = folder(in: picked)
            .appending(path: fileName(for: slot.credentialID), directoryHint: .notDirectory)
        guard manager.fileExists(atPath: target.path(percentEncoded: false)) else {
            return
        }
        do {
            try manager.removeItem(at: target)
        } catch {
            throw KeySlotError.notRemoved(error.localizedDescription)
        }
    }
}
