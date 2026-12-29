// apps/macos/App/AppModel.swift (envsurance)
import AppKit
import EnvsuranceCore
import Observation
import OSLog

/// The app's state and its work: the settings and where they are saved, the checks that back up on schedule,
/// the watcher that tells when files change, and new files and projects.
@Observable
final class AppModel {
    /// What the app keeps between launches.
    private(set) var settings: Settings
    /// A problem with the settings file, shown at the top of setup and of Settings.
    private(set) var settingsProblem: LocalizedStringResource?
    /// The state of the last check, for the menu.
    private(set) var backup: BackupState = .idle
    /// The time the menu's "2 minutes ago" counts from. It moves every 30 seconds, so the menu stays current.
    private(set) var now = Date()
    /// Projects and folders found since the last time the user decided, waiting for the user. Their files stay
    /// out of every backup until the user includes them.
    private(set) var waiting: [WaitingGroup] = []

    /// Where the settings are saved, or nil when the app cannot reach its own folder.
    private let store: SettingsStore?
    /// True when the settings file comes from a later version of the app: this one then changes nothing.
    private let isReadOnly: Bool
    private let logger = Logger(subsystem: "com.envsurance.app", category: "app")

    /// The restores that wait for the user to say whether they are right. It and the app's state hold each other for
    /// as long as the app runs.
    @ObservationIgnored private(set) lazy var checks = RestoreChecks(model: self)
    /// What tells the user about new files, projects that wait and failures. It is held the same way.
    @ObservationIgnored private(set) lazy var announcer = Announcer(model: self)
    /// Whether macOS opens the app at login. It is held the same way.
    @ObservationIgnored private(set) lazy var loginItem = LoginItem(model: self)

    private let watcher = FolderWatcher()
    /// The watched folders' scopes, open while the watcher watches them.
    @ObservationIgnored private var watchAccess: FolderAccess?
    /// What the watcher watches, to tell when that changes.
    @ObservationIgnored private var watched: WatchedChoices?
    @ObservationIgnored private var changeFilter: ChangeFilter?
    /// When a file that matters last changed, as the watcher saw it. The menu shows it until its check starts.
    private(set) var lastChange: Date?
    /// When the app started its work. The watcher sees nothing of what changed before that.
    @ObservationIgnored private var openedAt: Date?
    /// When a check that failed is tried again, or nil after a check that went well.
    @ObservationIgnored private var retryAt: Date?
    /// Set when a check is wanted as soon as the running one ends.
    @ObservationIgnored private var checkRequested = false
    @ObservationIgnored private var started = false

    /// How long a failed check waits before it is tried again.
    private static let retryDelay: TimeInterval = 900
    /// How often the app looks at the clock: the menu's times and the schedule move at this pace.
    private static let tick: Duration = .seconds(30)
    /// How many snapshots the menu lists under Recent Backups.
    static let recentCount = 8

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

    /// Whether a restore stashes the files it replaces: the user wants it to, and the app can remember to ask whether
    /// the restore was right.
    var stashesReplacedFiles: Bool {
        settings.stashesReplacedFiles && !isReadOnly
    }

    /// Whether setup still has to run.
    var needsSetup: Bool {
        !settings.setupComplete
    }

    /// Whether the watcher saw a change that matters since the last check started, so a check follows it.
    var isChangeWaiting: Bool {
        guard let lastChange, settings.schedule.mode == .whenFilesChange else {
            return false
        }
        guard let lastCheck = settings.lastCheck else {
            return true
        }
        return lastChange > lastCheck
    }

    /// This Mac's snapshots, newest first, for the menu.
    var recentBackups: [BackupRecord] {
        Array(settings.history.reversed().prefix(AppModel.recentCount))
    }

    /// Where a restore reads backups and puts files back, once setup has chosen them.
    var restorePlaces: RestoreModel.Places? {
        guard let destination = settings.destination else {
            return nil
        }
        return RestoreModel.Places(
            backupFolder: destination.folder,
            macFolderName: destination.macFolderName,
            folders: settings.folders,
            recipient: settings.recipient
        )
    }

    // MARK: Starting

    /// Starts the work that runs while the app is open: the clock, the watcher and the first check. Runs once.
    func start() {
        guard !started else {
            return
        }
        started = true
        openedAt = Date()
        if settings.history.isEmpty, let last = settings.lastBackup {
            // Settings from before the history existed: the last snapshot starts it.
            update { $0.remember(last) }
        }
        Task {
            await followChanges()
        }
        Task {
            await keepTime()
        }
        Task {
            await refreshWatching()
            await checkIfDue()
        }
    }

    /// Looks at the schedule right away, as after the Mac wakes: a check missed while it slept runs now.
    func wake() {
        Task {
            await checkIfDue()
        }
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
        Task {
            await refreshWatching()
        }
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

    // MARK: Setup

    /// Finishes setup: takes the editor's choices and the confirmed key, and saves the first snapshot. Setup
    /// counts as finished only once that snapshot is saved.
    func finishSetup(with editor: PlanEditor, recipient: String) async throws -> BackupOutcome {
        apply(editor)
        update { $0.recipient = recipient }
        backup = .running
        let date = Date()
        do {
            let outcome = try await runBackup(previousFingerprint: nil, date: date)
            update { settings in
                settings.setupComplete = true
                settings.lastCheck = date
            }
            backup = .idle
            await refreshWatching()
            return outcome
        } catch {
            backup = .idle
            throw error
        }
    }

    // MARK: The key

    /// Whether the user can reset the key: setup has finished, and what they choose can be saved.
    var canResetKey: Bool {
        !needsSetup && !isReadOnly && settings.recipient != nil
    }

    /// Takes a new key, by its public half, in place of the one in use. A backup of everything is saved with it first,
    /// changed or not, and the new key counts only once that one is saved: until then, and when it can't be saved, the
    /// key in use stays. The earlier backups open with the key they were saved with.
    func resetKey(to recipient: String) async throws -> BackupRecord {
        guard canResetKey else {
            throw AppProblem.noKey
        }
        guard !backup.isRunning else {
            throw AppProblem.backupRunning
        }
        let before = backup
        backup = .running
        let date = Date()
        do {
            let outcome = try await runBackup(newKey: recipient, previousFingerprint: nil, date: date)
            guard case .saved(let record, _) = outcome else {
                // Everything found waits for the user, so there was nothing to save.
                throw BackupError.nothingToBackUp
            }
            logger.notice("Reset the key, with a snapshot of \(record.files, privacy: .public) files")
            update { $0.lastCheck = date }
            retryAt = nil
            announcer.backupWorked()
            backup = .idle
            return record
        } catch {
            logger.error("The key was not reset: \(String(describing: error), privacy: .private)")
            backup = before
            throw error
        }
    }

    // MARK: Checks

    /// Back Up Now, from the menu.
    func backUpNow() async {
        guard !needsSetup else {
            return
        }
        guard !backup.isRunning else {
            checkRequested = true
            return
        }
        await check()
    }

    /// Runs a check when the schedule, a failed check's retry or a request says one is due.
    func checkIfDue() async {
        guard !needsSetup, !backup.isRunning else {
            return
        }
        let date = Date()
        let isRetry = retryAt.map { date >= $0 } ?? false
        let isDue = settings.schedule.isDue(
            now: date,
            lastCheck: settings.lastCheck,
            lastChange: lastChange,
            opened: openedAt
        )
        guard checkRequested || isRetry || isDue else {
            return
        }
        let reason = reasonForCheck(isRetry: isRetry)
        logger.notice("A check starts: \(reason, privacy: .public)")
        await check()
    }

    /// What started a check that the schedule allowed, for the log.
    private func reasonForCheck(isRetry: Bool) -> String {
        if checkRequested {
            return "asked for during the last check"
        }
        if isRetry {
            return "a retry after a failure"
        }
        if isChangeWaiting {
            return "a change to a file a backup saves"
        }
        if let openedAt, openedAt > settings.lastCheck ?? .distantPast, settings.schedule.mode == .whenFilesChange {
            return "the first look after Envsurance opened"
        }
        return "the schedule"
    }

    /// One check: backs up what changed, takes note of new files and projects, and tells the user what needs
    /// them. The time it starts is saved first, so a check is never run twice for the same reason.
    private func check() async {
        checkRequested = false
        backup = .running
        let date = Date()
        update { $0.lastCheck = date }
        do {
            let outcome = try await runBackup(previousFingerprint: settings.lastBackup?.fingerprint, date: date)
            retryAt = nil
            announcer.backupWorked()
            switch outcome {
            case .saved(let record, _):
                logger.notice("Saved a snapshot of \(record.files, privacy: .public) files")
                backup = .idle
            case .unchanged:
                logger.notice("Nothing changed since the last snapshot")
                backup = .unchanged(date)
            }
        } catch {
            let reason = ErrorText.of(error)
            logger.error("A backup failed: \(String(describing: error), privacy: .private)")
            backup = .failed(reason)
            retryAt = Date().addingTimeInterval(AppModel.retryDelay)
            announcer.tell(failure: reason)
        }
        now = Date()
        if checkRequested {
            await check()
        }
    }

    /// One backup with the saved settings, or with `newKey`, the public half of a key that takes the place of the one
    /// in use once the backup is saved. Every folder's scope stays open until the backup has finished.
    private func runBackup(
        newKey: String? = nil,
        previousFingerprint: String?,
        date: Date
    ) async throws -> BackupOutcome {
        guard let destination = settings.destination else {
            throw AppProblem.noDestination
        }
        guard let recipient = newKey ?? settings.recipient else {
            throw AppProblem.noKey
        }
        let access = try FolderAccess.open(settings.folders + [destination.folder])
        defer { access.close() }
        keep(access.refreshed)
        let roots = access.roots(of: settings.folders)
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
            date: date,
            knownFiles: settings.knownFiles,
            knownGroups: settings.knownGroups,
            knownFolders: settings.knownFolders
        )
        let outcome = try await BackupRunner(age: AgeTool(folder: Helpers.folder)).run(request)
        let notes: BackupNotes
        switch outcome {
        case .saved(let record, let saved):
            notes = saved
            update { settings in
                if let newKey {
                    settings.takeKey(newKey, savedFirst: record)
                } else {
                    settings.lastBackup = record
                    settings.remember(record)
                }
            }
        case .unchanged(_, _, let unchanged):
            notes = unchanged
        }
        take(notes.arrivals)
        return outcome
    }

    /// Remembers what a check found, and has the user told about what is new: the files backed up for the first
    /// time, and each project or folder that waits, once.
    private func take(_ arrivals: Arrivals) {
        let waitingKeys = Set(arrivals.waiting.map(\.group.key))
        update { settings in
            settings.knownFiles = arrivals.fileKeys
            settings.knownGroups = (settings.knownGroups ?? []).union(arrivals.groupKeys)
            settings.knownFolders = Set(settings.folders.map(\.id))
            settings.announcedGroups.formIntersection(waitingKeys)
        }
        waiting = arrivals.waiting
        announcer.tell(newFiles: arrivals.newFiles)
    }

    // MARK: New projects

    /// The user's answer for a project or folder that waits: include its files from the next backup on, which
    /// starts at once, or leave it out. After a relaunch the app does not know the group yet, so a check finds
    /// it first.
    func decide(groupKey key: String, include: Bool) async {
        if !waiting.contains(where: { $0.group.key == key }), !backup.isRunning, !needsSetup {
            await check()
        }
        guard let group = waiting.first(where: { $0.group.key == key }) else {
            return
        }
        update { settings in
            settings.knownGroups = (settings.knownGroups ?? []).union([key])
            settings.announcedGroups.remove(key)
            if include {
                // Its files are known from now on, so the next backup does not name them as new.
                settings.knownFiles = (settings.knownFiles ?? []).union(group.fileKeys)
            } else {
                for item in group.leftOut where !settings.leftOut.contains(item) {
                    settings.leftOut.append(item)
                }
            }
        }
        waiting.removeAll { $0.group.key == key }
        Notifier.removeWaiting(key)
        guard include else {
            return
        }
        if backup.isRunning {
            checkRequested = true
        } else {
            await check()
        }
    }

    /// Leaves out a folder a restore just made inside a watched folder, so its copies are never backed up or
    /// announced as a new folder.
    func leaveOutRestoreFolder(_ folder: URL) {
        do {
            let access = try FolderAccess.open(settings.folders)
            defer { access.close() }
            for root in access.roots(of: settings.folders) {
                guard let inside = root.components(of: folder) else {
                    continue
                }
                let item = LeftOut(folderID: root.id, path: inside)
                update { settings in
                    if !settings.leftOut.contains(item) {
                        settings.leftOut.append(item)
                    }
                }
                return
            }
        } catch {
            // The folders cannot be reached now; the next check reports it, and the copies then wait as a new
            // folder the user can leave out.
            logger.error("A restore folder was not left out: \(String(describing: error), privacy: .private)")
        }
    }

    // MARK: Restores

    /// Remembers the snapshot a restore saved of the files it replaced, so Backups lists it.
    func rememberBeforeRestore(_ record: BackupRecord) {
        update { $0.remember(record) }
    }

    /// Whether to ask, after a restore that brought files back, if it was useful: never twice in 30 days, and
    /// never again once the user says so.
    var shouldAskForSupport: Bool {
        guard !settings.supportNeverAsk else {
            return false
        }
        guard let asked = settings.supportAskedAt else {
            return true
        }
        return Date().timeIntervalSince(asked) >= 30 * 86_400
    }

    /// Notes that the question was asked now.
    func askedForSupport() {
        update { $0.supportAskedAt = Date() }
    }

    /// Never asks again.
    func neverAskForSupport() {
        update { $0.supportNeverAsk = true }
    }

    // MARK: The backup folder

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

    // MARK: Watching

    /// What the watcher depends on: when it changes, the watcher starts again.
    private struct WatchedChoices: Equatable {
        let folders: [PickedFolder]
        let selection: Selection
        let watches: Bool
    }

    /// Watches the folders when backups run as files change, and stops watching otherwise.
    private func refreshWatching() async {
        let wanted = WatchedChoices(
            folders: settings.folders,
            selection: settings.selection,
            watches: settings.setupComplete && settings.schedule.mode == .whenFilesChange
        )
        guard wanted != watched else {
            return
        }
        watched = wanted
        watchAccess?.close()
        watchAccess = nil
        changeFilter = nil
        guard wanted.watches, !wanted.folders.isEmpty else {
            await watcher.stop()
            let reason = reasonForNotWatching
            logger.notice("Not watching the folders: \(reason, privacy: .public)")
            return
        }
        do {
            let access = try FolderAccess.open(wanted.folders)
            let urls = wanted.folders.compactMap { access.url(for: $0.id) }
            watchAccess = access
            changeFilter = ChangeFilter(selection: wanted.selection, roots: urls)
            let isWatching = await watcher.watch(urls)
            if isWatching {
                logger.notice("Watching \(urls.count, privacy: .public) folders for changes")
            } else {
                logger.error("macOS would not watch the folders; the daily check still runs")
            }
        } catch {
            // A folder that is gone is reported by the next check, which runs at least once a day.
            logger.error("The folders could not be watched: \(String(describing: error), privacy: .private)")
            await watcher.stop()
        }
    }

    /// Why the watcher does not watch, for the log.
    private var reasonForNotWatching: String {
        if !settings.setupComplete {
            return "setup has not finished"
        }
        if settings.schedule.mode != .whenFilesChange {
            return "backups run on a timer or at a set time"
        }
        return "no folder is chosen"
    }

    /// Takes note of each change that can change a backup. Every batch leaves its counts in the log, so a change
    /// the watcher never saw can be told from one it saw and set aside.
    private func followChanges() async {
        for await batch in watcher.changes {
            guard let changeFilter else {
                continue
            }
            let inside = batch.filter { changeFilter.contains($0) }.count
            let saved = batch.filter { changeFilter.matters($0) }.count
            let counts = "\(batch.count) changes, \(inside) inside the watched folders, \(saved) that a backup saves"
            logger.info("Saw \(counts, privacy: .public)")
            guard saved > 0 else {
                continue
            }
            lastChange = Date()
            logger.notice("A file a backup saves changed; a check follows a minute without changes")
        }
    }

    /// Moves the menu's clock and looks at the schedule, every 30 seconds while the app runs. The clock keeps
    /// counting while the Mac sleeps, so the first look after it wakes catches up.
    private func keepTime() async {
        while true {
            do {
                try await Task.sleep(for: AppModel.tick)
            } catch {
                return
            }
            now = Date()
            await checkIfDue()
        }
    }

    /// Takes fresh bookmarks for folders that moved or whose bookmark went stale.
    func keep(_ refreshed: [PickedFolder]) {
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
                if settings.stashFolder?.id == folder.id {
                    settings.stashFolder = folder
                }
                for index in settings.restoreChecks.indices
                where settings.restoreChecks[index].folder?.picked.id == folder.id {
                    settings.restoreChecks[index].folder?.picked = folder
                }
            }
        }
    }
}
