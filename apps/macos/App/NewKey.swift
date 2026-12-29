// apps/macos/App/NewKey.swift (envsurance)
import EnvsuranceCore
import Foundation
import Observation

/// A key Envsurance makes for the user, from its making until they have pasted it back, which shows that they saved it.
/// Setup's key step and Reset Key in Settings each hold one. The app keeps the key nowhere else, and it is gone once it
/// is let go of.
@Observable
final class NewKey {
    private(set) var key: AgeKey?
    private(set) var isMaking = false
    /// Why the key could not be made.
    private(set) var problem: LocalizedStringResource?
    /// What the user pasted back.
    var confirmation = ""
    /// Whether the user pasted the key back.
    private(set) var isConfirmed = false
    private(set) var note: LocalizedStringResource?
    private(set) var policyNote: LocalizedStringResource?
    /// Told once, when the user has pasted the key back.
    @ObservationIgnored private let confirmed: (AgeKey) -> Void

    init(confirmed: @escaping (AgeKey) -> Void = { _ in }) {
        self.confirmed = confirmed
    }

    /// The name the key goes by in passkey apps, on its policy and wherever the app speaks of it.
    var name: String? {
        key.map { KeySlot.suggestedName(recipient: $0.recipient) }
    }

    /// Makes the key the first time it is needed. Coming back to it finds the same key.
    func makeIfNeeded() async {
        guard key == nil, !isMaking else {
            return
        }
        isMaking = true
        problem = nil
        do {
            key = try await AgeTool(folder: Helpers.folder).generateKey()
        } catch {
            problem = ErrorText.of(error)
        }
        isMaking = false
    }

    func copy() {
        guard let key else {
            return
        }
        Clipboard.copySecret(key.identity)
        note = "Copied. Save it in your password manager, then paste it back below."
    }

    /// Puts what the clipboard holds into the field, and checks it.
    func pasteConfirmation() {
        confirmation = Clipboard.text ?? ""
        checkConfirmation()
    }

    /// Confirms the key when the field holds it.
    func checkConfirmation() {
        guard let key, !isConfirmed else {
            return
        }
        let typed = confirmation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else {
            note = nil
            return
        }
        guard AgeFormat.identity(from: typed) == key.identity else {
            note = "That doesn't match yet. Check that you copied the whole key."
            return
        }
        isConfirmed = true
        confirmation = ""
        if Clipboard.clear(ifHolding: key.identity) {
            note = "Key confirmed. Envsurance cleared it from your clipboard."
        } else {
            note = "Key confirmed."
        }
        confirmed(key)
    }

    /// Lets go of the key, and of everything around it.
    func letGo() {
        key = nil
        problem = nil
        confirmation = ""
        isConfirmed = false
        note = nil
        policyNote = nil
    }

    // MARK: The policy

    /// Saves the policy PDF where the user chooses, never inside the folder backups go to: a key kept beside the
    /// backups it opens protects nothing. A folder that syncs to a cloud takes it only once the user confirms.
    func savePolicy(for destination: Destination?) {
        guard let key, let name else {
            return
        }
        var chosen: URL?
        while chosen == nil, let url = Panels.savePolicy(ofKeyNamed: name) {
            if let destination, isInside(destination.folder, url) {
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
            name: name,
            macName: MacName.current,
            destination: words(for: destination),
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

    /// Whether `url` is in `folder`.
    private func isInside(_ folder: PickedFolder, _ url: URL) -> Bool {
        let picked = URL(filePath: folder.path, directoryHint: .isDirectory)
        var base = picked.standardizedFileURL.path(percentEncoded: false)
        if !base.hasSuffix("/") {
            base += "/"
        }
        return url.standardizedFileURL.path(percentEncoded: false).hasPrefix(base)
    }

    /// Where the backups go, for the policy.
    private func words(for destination: Destination?) -> String {
        guard let destination else {
            return String(localized: "the folder you chose")
        }
        let parts = [Home.display(destination.folder.path), Destination.appFolderName, destination.macFolderName]
        return parts.joined(separator: "/")
    }
}
