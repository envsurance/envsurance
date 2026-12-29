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

    /// The key setup makes. It is let go of when setup finishes, or takes another key.
    @ObservationIgnored private(set) lazy var newKey = NewKey { [weak self] key in
        self?.hold(identity: key.identity, recipient: key.recipient)
    }
    /// The public half of the confirmed key: the only part the app keeps.
    private(set) var recipient: String?
    /// Whether the user chose to paste a key they already have.
    var usesOwnKey = false
    /// The key the user already has, pasted.
    var ownKey = ""
    /// Why the key the user pasted can't be used.
    private(set) var keyProblem: LocalizedStringResource?
    /// What became of a key that isn't new: the user's own, or the one that opened a backup.
    private(set) var keyNote: LocalizedStringResource?
    /// The passkeys of the confirmed key in the backup folder.
    let passkeys = PasskeyShelf()
    /// The confirmed key, held so a passkey can seal it, and let go of with the new key once the first snapshot is
    /// saved. A key that came from setup's restore is not held.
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

    /// Makes the key the first time the key step shows, unless the user has one already.
    func makeKeyIfNeeded() async {
        guard recipient == nil, !usesOwnKey else {
            return
        }
        await newKey.makeIfNeeded()
    }

    /// Goes back to a new key from the field for the user's own.
    func makeNewKeyInstead() async {
        usesOwnKey = false
        ownKey = ""
        keyProblem = nil
        await makeKeyIfNeeded()
    }

    /// Takes a key the user has proved they have, and holds it so a passkey can seal it.
    private func hold(identity: String?, recipient: String) {
        self.recipient = recipient
        heldIdentity = identity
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
            hold(identity: identity, recipient: found)
            ownKey = ""
            newKey.letGo()
            keyNote = "Your key is set. Envsurance keeps only its public half."
        } catch {
            keyProblem = ErrorText.of(error)
        }
    }

    // MARK: Passkeys

    /// Why a passkey can't be added in setup, or nil when one can.
    var passkeyBlock: LocalizedStringResource? {
        if let block = PasskeySupport.block {
            return block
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
            newKey.letGo()
            // Its passkeys are added in Settings: the key that opened the backup was let go of.
            hold(identity: nil, recipient: found)
            keyNote = "You opened a backup, so new backups use the key that opened it."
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
            newKey.letGo()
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
