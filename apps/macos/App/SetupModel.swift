// apps/macos/App/SetupModel.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import Foundation
import Observation
import SwiftUI

/// The state of the setup window: the step, the choices, the key, and the first snapshot.
@Observable
final class SetupModel {
    var step: SetupStep = .welcome
    /// The choices of steps 2 to 5. Replaced with the saved choices when the window opens. `Settings` is named with
    /// its module in this file: SwiftUI, imported here for `AuthorizationController`, has a `Settings` scene too.
    private(set) var editor = PlanEditor(settings: EnvsuranceCore.Settings())

    /// The new key, while setup shows it. Let go of when setup finishes.
    private(set) var key: AgeKey?
    private(set) var isMakingKey = false
    private(set) var keyProblem: LocalizedStringResource?
    /// The public half of the confirmed key: the only part the app keeps.
    private(set) var recipient: String?
    /// What the user pasted back to confirm the key.
    var confirmation = ""
    /// Whether the user chose to paste a key they already have.
    var usesOwnKey = false
    /// The key the user already has, pasted.
    var ownKey = ""
    private(set) var keyNote: LocalizedStringResource?
    private(set) var policyNote: LocalizedStringResource?
    /// The passkeys of the confirmed key in the backup folder.
    let passkeys = PasskeyShelf()
    /// The confirmed key, held so a passkey can seal it, and let go of with the new key once the first snapshot is
    /// saved. A key that came from setup's restore is not held: its passkeys are added in Settings.
    private var heldIdentity: String?

    private(set) var firstBackup: FirstBackup = .notStarted
    /// Setup's restore from a backup, while its sheet is open.
    private(set) var restore: RestoreModel?

    private var started = false

    /// Starts from the saved choices, once, when the window first opens.
    func start(with settings: EnvsuranceCore.Settings) {
        guard !started else {
            return
        }
        started = true
        editor = PlanEditor(settings: settings)
        editor.startScan()
    }

    var keyIsConfirmed: Bool {
        recipient != nil
    }

    private var tool: AgeTool {
        AgeTool(folder: Helpers.folder)
    }

    // MARK: The key

    /// Makes the key the first time the key step shows. Coming back to the step keeps the same key.
    func makeKeyIfNeeded() async {
        guard key == nil, recipient == nil, !isMakingKey, !usesOwnKey else {
            return
        }
        isMakingKey = true
        keyProblem = nil
        do {
            key = try await tool.generateKey()
        } catch {
            keyProblem = ErrorText.of(error)
        }
        isMakingKey = false
    }

    func copyKey() {
        guard let key else {
            return
        }
        Clipboard.copySecret(key.identity)
        keyNote = "Copied. Save it in your password manager, then paste it back below."
    }

    /// Puts what the clipboard holds into the field, and checks it.
    func pasteConfirmation() {
        confirmation = Clipboard.text ?? ""
        checkConfirmation()
    }

    /// Confirms the key when the field holds it.
    func checkConfirmation() {
        guard let key, recipient == nil else {
            return
        }
        let typed = confirmation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else {
            keyNote = nil
            return
        }
        guard AgeFormat.identity(from: typed) == key.identity else {
            keyNote = "That doesn't match yet. Check that you copied the whole key."
            return
        }
        recipient = key.recipient
        heldIdentity = key.identity
        confirmation = ""
        if Clipboard.clear(ifHolding: key.identity) {
            keyNote = "Key confirmed. Envsurance cleared it from your clipboard."
        } else {
            keyNote = "Key confirmed."
        }
        passkeys.load(backupFolder: editor.destination?.folder, recipient: recipient)
    }

    /// Uses the key the user pasted: keeps its public half, then lets the key go.
    func useOwnKey() async {
        keyProblem = nil
        do {
            let found = try await tool.recipient(forPasted: ownKey)
            let identity = AgeFormat.identity(from: ownKey)
            if let identity {
                _ = Clipboard.clear(ifHolding: identity)
            }
            recipient = found
            heldIdentity = identity
            ownKey = ""
            key = nil
            keyNote = "Your key is set. Envsurance keeps only its public half."
            passkeys.load(backupFolder: editor.destination?.folder, recipient: found)
        } catch {
            keyProblem = ErrorText.of(error)
        }
    }

    // MARK: Passkeys

    /// Why a passkey can't be added in setup, or nil when one can.
    var passkeyBlock: LocalizedStringResource? {
        if !PasskeySupport.isAvailable {
            return "This copy of Envsurance isn't signed for passkeys. The copy from envsurance.com or Homebrew is."
        }
        if editor.destination == nil {
            return "Choose where backups go first, under Where and when."
        }
        if heldIdentity == nil {
            return "Add a passkey later in Settings, under Key, where you paste your key once."
        }
        return nil
    }

    /// Adds a passkey that seals the confirmed key, with its slot in the backup folder.
    func addPasskey(using controller: AuthorizationController) async {
        guard let heldIdentity, let recipient, let folder = editor.destination?.folder else {
            return
        }
        await passkeys.add(identity: heldIdentity, recipient: recipient, backupFolder: folder, using: controller)
    }

    func removePasskey(_ slot: KeySlot) {
        guard let folder = editor.destination?.folder else {
            return
        }
        passkeys.remove(slot, backupFolder: folder)
    }

    /// Saves the policy PDF where the user chooses, never inside the backup folder: a key kept beside the
    /// backups it opens protects nothing. A folder that syncs to a cloud takes it only once the user confirms.
    func savePolicy(destination: String) {
        guard let key else {
            return
        }
        var chosen: URL?
        while chosen == nil, let url = Panels.savePolicy() {
            if isInBackupFolder(url) {
                policyNote = """
                    Save your policy somewhere other than your backup folder. Anyone who can open that folder \
                    could then open your backups.
                    """
                return
            }
            if SyncedFolder.isSynced(url.deletingLastPathComponent(), home: Home.url), !Panels.confirmSyncedPolicy() {
                continue
            }
            chosen = url
        }
        guard let url = chosen else {
            return
        }
        let document = PolicyDocument(
            identity: key.identity,
            macName: MacName.current,
            destination: destination,
            made: Date()
        )
        do {
            try PolicyPDF.save(document, to: url)
            // The saved file shows whether its folder syncs even where the sandbox kept the folder itself from
            // view, as with Desktop and Documents in iCloud.
            if SyncedFolder.isSynced(url, home: Home.url) {
                policyNote = """
                    Policy saved, but that folder syncs to the cloud, so your key went with it. Print the PDF or \
                    move it somewhere offline, then delete it there.
                    """
            } else {
                policyNote = "Policy saved. Print it or keep it offline, apart from your backups."
            }
        } catch {
            policyNote = ErrorText.of(error)
        }
    }

    /// Whether `url` is in the folder backups go to.
    private func isInBackupFolder(_ url: URL) -> Bool {
        guard let folder = editor.destination?.folder.path else {
            return false
        }
        var base = URL(filePath: folder, directoryHint: .isDirectory).standardizedFileURL.path(percentEncoded: false)
        if !base.hasSuffix("/") {
            base += "/"
        }
        return url.standardizedFileURL.path(percentEncoded: false).hasPrefix(base)
    }

    // MARK: Restoring from a backup

    /// Opens setup's restore, for a Mac that had Envsurance before.
    func startRestore(model: AppModel) {
        restore = RestoreModel(model: model)
    }

    /// Closes setup's restore, letting go of what it opened.
    func endRestore() {
        restore?.close()
        restore = nil
    }

    /// Takes what setup's restore chose and goes on with setup: new backups go to the same backup folder, into
    /// this Mac's folder, with the key that opened the backup, and the folders the user allowed are watched.
    func continueAfterRestore() {
        guard let restore, let places = restore.places else {
            return
        }
        for folder in places.folders where !editor.folders.contains(where: { $0.id == folder.id }) {
            editor.folders.append(folder)
        }
        let picked = URL(filePath: places.backupFolder.path, directoryHint: .isDirectory)
        editor.destination = Destination(
            service: CloudService.guess(for: picked, home: Home.url),
            folder: places.backupFolder,
            macFolderName: places.macFolderName
        )
        if let found = restore.keyRecipient {
            recipient = found
            key = nil
            keyNote = "You opened a backup, so new backups use the key that opened it."
            passkeys.load(backupFolder: places.backupFolder, recipient: found)
        }
        endRestore()
        editor.startScan()
        step = .folders
    }

    // MARK: The first snapshot

    /// Saves the first snapshot, once. A failed one can be tried again.
    func runFirstBackup(model: AppModel) async {
        if case .running = firstBackup {
            return
        }
        if case .saved = firstBackup {
            return
        }
        guard let recipient else {
            firstBackup = .failed(ErrorText.of(AppProblem.noKey))
            return
        }
        firstBackup = .running
        do {
            switch try await model.finishSetup(with: editor, recipient: recipient) {
            case .saved(let record, _):
                firstBackup = .saved(files: record.files, projects: record.projects)
            case .unchanged(let files, let projects, _):
                firstBackup = .saved(files: files, projects: projects)
            }
            // The key's work is done: the app keeps its public half only.
            key = nil
            heldIdentity = nil
        } catch {
            firstBackup = .failed(ErrorText.of(error))
        }
    }

    var firstBackupSaved: Bool {
        if case .saved = firstBackup {
            return true
        }
        return false
    }
}
