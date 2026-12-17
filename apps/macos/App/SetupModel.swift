// apps/macos/App/SetupModel.swift (envsurance)
import EnvsuranceCore
import Foundation
import Observation

/// The state of the setup window: the step, the choices, the key, and the first snapshot.
@Observable
final class SetupModel {
    var step: SetupStep = .welcome
    /// The choices of steps 2 to 5. Replaced with the saved choices when the window opens.
    private(set) var editor = PlanEditor(settings: Settings())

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

    private(set) var firstBackup: FirstBackup = .notStarted

    private var started = false

    /// Starts from the saved choices, once, when the window first opens.
    func start(with settings: Settings) {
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
        confirmation = ""
        if Clipboard.clear(ifHolding: key.identity) {
            keyNote = "Key confirmed. Envsurance cleared it from your clipboard."
        } else {
            keyNote = "Key confirmed."
        }
    }

    /// Uses the key the user pasted: keeps its public half, then lets the key go.
    func useOwnKey() async {
        keyProblem = nil
        do {
            let found = try await tool.recipient(forPasted: ownKey)
            if let identity = AgeFormat.identity(from: ownKey) {
                _ = Clipboard.clear(ifHolding: identity)
            }
            recipient = found
            ownKey = ""
            key = nil
            keyNote = "Your key is set. Envsurance keeps only its public half."
        } catch {
            keyProblem = ErrorText.of(error)
        }
    }

    /// Saves the policy PDF where the user chooses.
    func savePolicy(destination: String) {
        guard let key, let url = Panels.savePolicy() else {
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
            policyNote = "Policy saved."
        } catch {
            policyNote = ErrorText.of(error)
        }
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
