// apps/macos/App/Stash/RestoreChecks.swift (envsurance)
import AppKit
import EnvsuranceCore
import Observation
import OSLog

/// The restores the user has not checked yet, and their answers. A restore stashes a plain copy of each file it
/// replaces through here; then the question whether it brought back the right files waits, on the restore's last
/// screen, in Backups and in the menu, until the user answers: yes deletes the copies, no puts the old files back.
@Observable
final class RestoreChecks {
    /// What the user answered.
    enum Answer: Equatable {
        /// The restored files stay, and the copies are deleted.
        case kept
        /// The old files are back, and the copies are gone.
        case putBack
    }

    /// The answers given since the app started, for the screen that asked.
    private(set) var answers: [RestoreCheck.ID: Answer] = [:]
    /// The checks an answer is being carried out for.
    private(set) var working: Set<RestoreCheck.ID> = []
    /// What went wrong with an answer, in words.
    private(set) var problems: [RestoreCheck.ID: LocalizedStringResource] = [:]
    /// The checks with a copy that Git can list, because its repository's private list could not be changed.
    private(set) var seenByGit: Set<RestoreCheck.ID> = []
    /// Where the copies made since the app started are. The settings hold no path, so after a relaunch a look
    /// through the folders finds them.
    @ObservationIgnored private var known: [RestoreCheck.ID: [Stash.Copy]] = [:]

    private let model: AppModel
    private let logger = Logger(subsystem: "com.envsurance.app", category: "restore")

    init(model: AppModel) {
        self.model = model
    }

    /// The checks that wait for an answer, newest first.
    var open: [RestoreCheck] {
        model.settings.restoreChecks.reversed()
    }

    /// The check with this id, while it waits.
    func check(_ id: RestoreCheck.ID) -> RestoreCheck? {
        model.settings.restoreChecks.first { $0.id == id }
    }

    // MARK: Stashing

    /// Stashes `files`, which a restore of the backup saved at `backup` is about to replace, where the settings say,
    /// keeps the copies out of Git, and remembers the question. Throws, with no copy left, when one can't be made.
    /// `access` has `folders` open, and the folder for the copies when there is one.
    func stash(_ files: [URL], backup: Date, folders: [PickedFolder], access: FolderAccess) throws -> RestoreCheck.ID {
        let roots = access.roots(of: folders)
        var reachable = roots.map(\.url)
        var place = Stash.Place.besideFiles
        if let folder = model.settings.stashFolder {
            guard let url = access.url(for: folder.id) else {
                throw AppProblem.folderGone(folder.path)
            }
            place = .folder(folder, url: url)
            reachable.append(url)
        }
        let made = try Stash.make(of: files, in: place, roots: roots, home: Home.url, backup: backup, date: Date())
        let listed = GitExclude.hide(made.copies.map(\.url), within: reachable)
        let counts = "\(made.copies.count) files, \(listed.count) of them in a repository that can list them"
        logger.notice("Stashed the files a restore replaces: \(counts, privacy: .public)")
        known[made.check.id] = made.copies
        if !listed.isEmpty {
            seenByGit.insert(made.check.id)
        }
        model.update { $0.restoreChecks.append(made.check) }
        return made.check.id
    }

    // MARK: Answers

    /// The restore is right: deletes the copies.
    func keepRestored(_ check: RestoreCheck, places: RestoreModel.Places) async {
        await answer(.kept, to: check, places: places) { copies, base, _ in
            try Stash.remove(copies, base: base)
        }
    }

    /// The restore is wrong: puts the old files back. What they replace is saved first, encrypted, as every restore
    /// does, so nothing the user changed since is lost.
    func putOldBack(_ check: RestoreCheck, places: RestoreModel.Places) async {
        await answer(.putBack, to: check, places: places) { [model] copies, base, access in
            guard !copies.isEmpty else {
                throw AppProblem.copiesGone
            }
            if let recipient = places.recipient {
                let record = try await BackupRunner(age: AgeTool(folder: Helpers.folder)).saveExact(
                    copies.map(\.original),
                    home: Home.url,
                    snapshotFolder: places.snapshotFolder(access),
                    recipient: recipient,
                    date: Date()
                )
                if let record {
                    model.rememberBeforeRestore(record)
                }
            }
            try Stash.putBack(copies, base: base)
        }
    }

    /// Shows the copies in Finder.
    func show(_ check: RestoreCheck, places: RestoreModel.Places) async {
        problems[check.id] = nil
        do {
            let access = try open(check, places: places)
            defer { access.close() }
            let copies = try await copies(of: check, places: places, access: access)
            guard !copies.isEmpty else {
                throw AppProblem.copiesGone
            }
            NSWorkspace.shared.activateFileViewerSelecting(copies.map(\.url))
        } catch {
            problems[check.id] = ErrorText.of(error)
        }
    }

    /// Carries out an answer with the copies that are still there, then lets the check go.
    private func answer(
        _ answer: Answer,
        to check: RestoreCheck,
        places: RestoreModel.Places,
        with work: ([Stash.Copy], URL?, FolderAccess) async throws -> Void
    ) async {
        guard working.insert(check.id).inserted else {
            return
        }
        defer { working.remove(check.id) }
        problems[check.id] = nil
        do {
            let access = try open(check, places: places)
            defer { access.close() }
            let copies = try await copies(of: check, places: places, access: access)
            let base = check.folder.flatMap { folder in
                access.url(for: folder.picked.id)?.appending(path: folder.name, directoryHint: .isDirectory)
            }
            try await work(copies, base, access)
            logger.notice("A restore was checked: \(answer == .kept ? "right" : "undone", privacy: .public)")
            answers[check.id] = answer
            known[check.id] = nil
            seenByGit.remove(check.id)
            model.update { settings in
                settings.restoreChecks.removeAll { $0.id == check.id }
            }
        } catch {
            logger.error("An answer was not carried out: \(String(describing: error), privacy: .private)")
            problems[check.id] = ErrorText.of(error)
        }
    }

    /// Opens every folder an answer needs: the backup folder, the watched folders, and the one the copies are in.
    private func open(_ check: RestoreCheck, places: RestoreModel.Places) throws -> FolderAccess {
        let stash = check.folder?.picked
        let access = try FolderAccess.open([places.backupFolder] + places.folders + [stash].compactMap { $0 })
        model.keep(access.refreshed)
        return access
    }

    /// The copies of `check` that are there now.
    private func copies(
        of check: RestoreCheck,
        places: RestoreModel.Places,
        access: FolderAccess
    ) async throws -> [Stash.Copy] {
        if let known = known[check.id] {
            return known.filter { FileManager.default.fileExists(atPath: $0.url.path(percentEncoded: false)) }
        }
        let found = try await Stash.find(
            check,
            roots: access.roots(of: places.folders),
            picked: check.folder.flatMap { access.url(for: $0.picked.id) },
            home: Home.url
        )
        known[check.id] = found
        return found
    }
}
