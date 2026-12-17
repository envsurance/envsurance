// apps/macos/App/AppModel.swift (envsurance)
import AppKit
import EnvsuranceCore
import Observation
import OSLog

/// The app's state: the settings, where they are saved, and Back Up Now.
@Observable
final class AppModel {
    /// What the app keeps between launches.
    private(set) var settings: Settings
    /// A problem with the settings file, shown at the top of setup and of Settings.
    private(set) var settingsProblem: LocalizedStringResource?
    /// The state of Back Up Now, for the menu.
    private(set) var backup: BackupState = .idle

    /// Where the settings are saved, or nil when the app cannot reach its own folder.
    private let store: SettingsStore?
    /// True when the settings file comes from a later version of the app: this one then changes nothing.
    private let isReadOnly: Bool
    private let logger = Logger(subsystem: "com.envsurance.app", category: "app")

    init() {
        var settings = Settings()
        var problem: LocalizedStringResource?
        var readOnly = false
        var store: SettingsStore?
        do {
            let found = try SettingsStore.inApplicationSupport()
            store = found
            do {
                if let saved = try found.load() {
                    settings = saved
                }
            } catch SettingsError.newerVersion {
                readOnly = true
                problem = "These settings come from a newer Envsurance. Update the app to change them."
            } catch {
                // The unreadable file stays beside the new one under a dated name, and setup starts again.
                do {
                    _ = try found.moveAside()
                    problem = "Envsurance couldn't read its settings, so setup starts again. The old file is kept."
                } catch {
                    readOnly = true
                    problem = "Envsurance can't read its settings or move them aside, so it changes nothing."
                }
            }
        } catch {
            problem = "Envsurance can't reach its own folder, so nothing you choose can be saved."
        }
        self.settings = settings
        self.settingsProblem = problem
        self.store = store
        self.isReadOnly = readOnly
    }

    /// Whether setup still has to run.
    var needsSetup: Bool {
        !settings.setupComplete
    }

    // MARK: Settings

    /// Changes the settings and saves them.
    func update(_ change: (inout Settings) -> Void) {
        guard !isReadOnly else {
            return
        }
        change(&settings)
        save()
    }

    /// Takes the choices of an editor into the settings.
    func apply(_ editor: PlanEditor) {
        update { settings in
            settings.folders = editor.folders
            settings.selection = editor.selection
            settings.leftOut = editor.leftOut
            settings.destination = editor.destination
            settings.schedule = editor.schedule
        }
    }

    /// Turns the failure notification on or off. Turning it on asks macOS for permission first, and returns
    /// false when it is not given.
    func setNotifyOnFailure(_ on: Bool) async -> Bool {
        if on {
            guard await Notifier.requestPermission() else {
                return false
            }
        }
        update { $0.notifyOnFailure = on }
        return true
    }

    private func save() {
        guard let store else {
            return
        }
        do {
            try store.save(settings)
        } catch {
            logger.error("The settings were not saved: \(String(describing: error), privacy: .private)")
            settingsProblem = ErrorText.of(error)
        }
    }

    // MARK: Backups

    /// Finishes setup: takes the editor's choices and the confirmed key, and saves the first snapshot. Setup
    /// counts as finished only once that snapshot is saved.
    func finishSetup(with editor: PlanEditor, recipient: String) async throws -> BackupOutcome {
        apply(editor)
        update { $0.recipient = recipient }
        let outcome = try await runBackup(previousFingerprint: nil)
        update { $0.setupComplete = true }
        return outcome
    }

    /// Back Up Now, from the menu.
    func backUpNow() async {
        guard !needsSetup, !backup.isRunning else {
            return
        }
        backup = .running
        do {
            let outcome = try await runBackup(previousFingerprint: settings.lastBackup?.fingerprint)
            switch outcome {
            case .saved:
                backup = .idle
            case .unchanged:
                backup = .unchanged(Date())
            }
        } catch {
            let reason = ErrorText.of(error)
            logger.error("A backup failed: \(String(describing: error), privacy: .private)")
            backup = .failed(reason)
            if settings.notifyOnFailure {
                await Notifier.postBackupFailed(reason)
            }
        }
    }

    /// Opens this Mac's snapshot folder in Finder, or the folder the user picked when there is no snapshot yet.
    func openBackupFolder() {
        guard let destination = settings.destination else {
            return
        }
        do {
            let access = try FolderAccess.open([destination.folder])
            defer { access.close() }
            guard let picked = access.url(for: destination.folder.id) else {
                return
            }
            let folder = destination.snapshotFolder(in: picked)
            let exists = FileManager.default.fileExists(atPath: folder.path(percentEncoded: false))
            NSWorkspace.shared.open(exists ? folder : picked)
        } catch {
            backup = .failed(ErrorText.of(error))
        }
    }

    /// One backup with the saved settings. Every folder's scope stays open until the backup has finished.
    private func runBackup(previousFingerprint: String?) async throws -> BackupOutcome {
        guard let destination = settings.destination else {
            throw AppProblem.noDestination
        }
        guard let recipient = settings.recipient else {
            throw AppProblem.noKey
        }
        let access = try FolderAccess.open(settings.folders + [destination.folder])
        defer { access.close() }
        keep(access.refreshed)
        let roots = settings.folders.compactMap { folder in
            access.url(for: folder.id).map { WatchedRoot(id: folder.id, url: $0) }
        }
        guard let picked = access.url(for: destination.folder.id) else {
            throw AppProblem.folderGone(destination.folder.path)
        }
        let request = BackupRequest(
            roots: roots,
            selection: settings.selection,
            leftOut: settings.leftOut,
            home: Home.url,
            snapshotFolder: destination.snapshotFolder(in: picked),
            recipient: recipient,
            previousFingerprint: previousFingerprint,
            date: Date()
        )
        let outcome = try await BackupRunner(age: AgeTool(folder: Helpers.folder)).run(request)
        if case .saved(let record, _) = outcome {
            update { $0.lastBackup = record }
        }
        return outcome
    }

    /// Takes fresh bookmarks for folders that moved or whose bookmark went stale.
    private func keep(_ refreshed: [PickedFolder]) {
        guard !refreshed.isEmpty else {
            return
        }
        update { settings in
            for folder in refreshed {
                if let index = settings.folders.firstIndex(where: { $0.id == folder.id }) {
                    settings.folders[index] = folder
                }
                if settings.destination?.folder.id == folder.id {
                    settings.destination?.folder = folder
                }
            }
        }
    }
}
