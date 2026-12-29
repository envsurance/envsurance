// apps/macos/App/RestoreModel.swift (envsurance)
import AppKit
import AuthenticationServices
import EnvsuranceCore
import Observation
import OSLog
import SwiftUI

/// One restore, from choosing a backup to putting its files back. Envsurance's window and setup's restore each hold
/// one. The key lives only while a backup is being opened, and the files a backup holds live only in memory, until the
/// restore is done or its window closes.
@Observable
final class RestoreModel {
    /// Where a restore reads backups and writes files.
    struct Places: Equatable {
        /// The folder the user picked for backups, with the Envsurance folder inside it.
        var backupFolder: PickedFolder
        /// This Mac's folder in it, where the snapshot of the files a restore replaces goes.
        var macFolderName: String
        /// The folders files may go back into: the watched folders, or the ones allowed during setup.
        var folders: [PickedFolder]
        /// The public half of the key this Mac's backups use now, for that snapshot. Taken from the key that opens a
        /// backup when unknown.
        var recipient: String?

        /// This Mac's folder of snapshots, once `access` has opened the backup folder.
        func snapshotFolder(_ access: FolderAccess) throws -> URL {
            guard let picked = access.url(for: backupFolder.id) else {
                throw AppProblem.folderGone(backupFolder.path)
            }
            return Destination.snapshotFolder(in: picked, macFolderName: macFolderName)
        }
    }

    /// Where the restore is.
    enum Stage: Equatable {
        /// No backup is chosen yet.
        case choose
        /// A backup is chosen, and the key is needed to open it.
        case locked
        case opening
        /// The backup is open: its files are listed.
        case opened
        /// Files are being written.
        case working
        /// The restore is done.
        case done(Outcome)
    }

    /// What a restore did.
    enum Outcome: Equatable {
        /// Files went back in place. `savedFirst` says whether the files they replaced were saved first, which is
        /// false when every file was missing, and `check` names the question whether the restore is right, when
        /// those files were stashed too.
        case putBack(files: Int, savedFirst: Bool, check: RestoreCheck.ID?)
        /// Files were copied into a new folder.
        case copied(files: Int, folder: URL)
    }

    /// A backup that is open: its files, and how each compares with this Mac.
    struct Opened {
        let snapshot: SnapshotFile
        let items: [RestoreItem]
        /// The public half of the key the files a restore replaces are saved with: the one this Mac's backups use now,
        /// never an earlier one that opened this backup.
        let recipient: String
    }

    private(set) var places: Places?
    private(set) var snapshots: [SnapshotFile] = []
    /// The passkeys' slots in the backup folder, of every key.
    private(set) var slots: [KeySlot] = []
    private(set) var listProblem: LocalizedStringResource?
    /// The chosen backup.
    var selectedID: SnapshotFile.ID?
    /// Where the user hands over the key. It is let go of as soon as the backup opens or the choice changes.
    let prompt = KeyPrompt()
    private(set) var stage: Stage = .choose
    /// Why a restore failed, once a backup is open.
    private(set) var problem: LocalizedStringResource?
    private(set) var opened: Opened?
    /// The files the user ticked, by name in the snapshot.
    var ticked: Set<String> = []
    /// Whether the done screen asks if the restore was useful. Decided once, when the restore ends.
    private(set) var asksForSupport = false
    /// The public half of the last key that opened a backup here, which setup's restore keeps for new backups.
    /// It can encrypt only, so it stays after the key is let go.
    private(set) var keyRecipient: String?

    private let model: AppModel
    private let logger = Logger(subsystem: "com.envsurance.app", category: "restore")

    init(model: AppModel) {
        self.model = model
    }

    private var tool: AgeTool {
        AgeTool(folder: Helpers.folder)
    }

    /// The chosen backup.
    var selected: SnapshotFile? {
        snapshots.first { $0.id == selectedID }
    }

    /// `places` with the public half of the key that opened a backup, where setup's restore knew none before.
    var placesWithKey: Places? {
        var known = places
        known?.recipient = places?.recipient ?? keyRecipient
        return known
    }

    // MARK: Choosing

    /// Reads the list of backups in `places`, and chooses the backup `id` when one is given.
    func load(places: Places, selecting id: SnapshotFile.ID? = nil) {
        if self.places != places {
            close()
        }
        self.places = places
        listProblem = nil
        do {
            let access = try FolderAccess.open([places.backupFolder])
            defer { access.close() }
            guard let picked = access.url(for: places.backupFolder.id) else {
                throw AppProblem.folderGone(places.backupFolder.path)
            }
            snapshots = try SnapshotFile.list(in: picked)
            slots = KeySlotStore.list(in: picked).slots
        } catch {
            snapshots = []
            slots = []
            listProblem = ErrorText.of(error)
        }
        prompt.slots = slotsForChoice
        if let id, id != selectedID, snapshots.contains(where: { $0.id == id }) {
            selectedID = id
            choiceChanged()
        }
    }

    /// Reads the list again, with everything else as it is: a restore or its answer may have added a backup.
    func reload() {
        if let places {
            load(places: places, selecting: selectedID)
        }
    }

    /// Lets go of what was opened when the user chooses another backup.
    func choiceChanged() {
        forget()
        prompt.slots = slotsForChoice
        stage = selectedID == nil ? .choose : .locked
    }

    /// The slots that can open the chosen backup: the ones of the key it was saved with, where this Mac knows which
    /// that is, and every slot otherwise.
    private var slotsForChoice: [KeySlot] {
        guard let selected, let name = model.settings.keyName(for: selected) else {
            return slots
        }
        return slots.filter { KeySlot.suggestedName(recipient: $0.recipient) == name }
    }

    /// Back to the list, after a restore or when the window closes: the key and the opened files are let go.
    func close() {
        forget()
        selectedID = nil
        keyRecipient = nil
        stage = .choose
    }

    /// Opens the chosen backup again after a restore, to restore more of it.
    func startOver() {
        forget()
        stage = selectedID == nil ? .choose : .locked
    }

    private func forget() {
        prompt.clear()
        opened = nil
        ticked = []
        problem = nil
        asksForSupport = false
    }

    // MARK: Opening

    /// Opens the chosen backup with the key the user typed or pasted, and compares each file with this Mac.
    func open() async {
        guard selected != nil, stage == .locked else {
            return
        }
        guard let identity = prompt.typedIdentity() else {
            return
        }
        stage = .opening
        await open(identity: identity)
    }

    /// Opens the chosen backup with the key a passkey gives.
    func openWithPasskey(using controller: AuthorizationController) async {
        guard selected != nil, stage == .locked else {
            return
        }
        stage = .opening
        guard let identity = await prompt.passkeyIdentity(using: controller) else {
            stage = .locked
            return
        }
        await open(identity: identity)
    }

    /// Opens the chosen backup with `identity`, and compares each file with this Mac. The key is let go of as soon
    /// as the backup is open.
    private func open(identity: String) async {
        guard let snapshot = selected, let places else {
            stage = .locked
            return
        }
        do {
            let access = try FolderAccess.open([places.backupFolder] + places.folders)
            defer { access.close() }
            let entries = try await SnapshotOpener(age: tool).entries(of: snapshot.url, identity: identity)
            let recipient: String
            if let current = places.recipient {
                recipient = current
            } else {
                recipient = try await tool.recipient(forPasted: identity)
            }
            let reachable = places.folders.compactMap { access.url(for: $0.id) }
            let items = RestoreItem.compare(entries, home: Home.url, reachable: reachable)
            prompt.accept(identity)
            keyRecipient = recipient
            opened = Opened(snapshot: snapshot, items: items, recipient: recipient)
            ticked = Set(items.filter(\.isTickedAtFirst).map(\.id))
            stage = .opened
        } catch {
            logger.error("A backup did not open: \(String(describing: error), privacy: .private)")
            prompt.problem = ErrorText.of(error)
            stage = .locked
        }
    }

    /// Takes one version of a file from the history the user opened, as if its backup had just been opened with only
    /// that file in it, so it goes back the way every restore does. `opener` is the public half of the key that opened
    /// the history, which saves the file it replaces only when this Mac has no key of its own yet.
    func take(_ version: FileVersion, openedWith opener: String) {
        guard let places else {
            return
        }
        let recipient = places.recipient ?? opener
        forget()
        selectedID = version.snapshot.id
        do {
            let access = try FolderAccess.open(places.folders)
            defer { access.close() }
            let reachable = places.folders.compactMap { access.url(for: $0.id) }
            let items = RestoreItem.compare([version.entry], home: Home.url, reachable: reachable)
            keyRecipient = recipient
            opened = Opened(snapshot: version.snapshot, items: items, recipient: recipient)
            ticked = Set(items.map(\.id))
            stage = .opened
        } catch {
            prompt.problem = ErrorText.of(error)
            stage = .locked
        }
    }

    /// Compares the opened files with this Mac again, after the folders files may go into changed.
    func recompare(with folders: [PickedFolder]) {
        guard var places, let opened else {
            return
        }
        places.folders = folders
        self.places = places
        do {
            let access = try FolderAccess.open(folders)
            defer { access.close() }
            let reachable = folders.compactMap { access.url(for: $0.id) }
            let entries = opened.items.map(\.entry)
            let items = RestoreItem.compare(entries, home: Home.url, reachable: reachable)
            self.opened = Opened(snapshot: opened.snapshot, items: items, recipient: opened.recipient)
            ticked = Set(items.filter(\.isTickedAtFirst).map(\.id))
            problem = nil
        } catch {
            problem = ErrorText.of(error)
        }
    }

    // MARK: Choosing files

    /// The ticked files.
    var tickedItems: [RestoreItem] {
        opened?.items.filter { ticked.contains($0.id) } ?? []
    }

    /// The ticked files that can go back in place: the ones inside a folder Envsurance may write to.
    var puttableItems: [RestoreItem] {
        tickedItems.filter { $0.state != .noAccess }
    }

    /// How many ticked files replace a file on this Mac, and how many put back one that is missing.
    var putBackCounts: (replaced: Int, missing: Int) {
        let items = puttableItems
        return (items.filter { $0.state != .missing }.count, items.filter { $0.state == .missing }.count)
    }

    func isTicked(_ item: RestoreItem) -> Bool {
        ticked.contains(item.id)
    }

    func setTicked(_ item: RestoreItem, _ on: Bool) {
        if on {
            ticked.insert(item.id)
        } else {
            ticked.remove(item.id)
        }
    }

    func tickAll() {
        ticked = Set(opened?.items.map(\.id) ?? [])
    }

    func tickNone() {
        ticked = []
    }

    // MARK: Restoring

    /// Puts the ticked files back in place. The files they replace are saved first, as a snapshot of their own in
    /// this Mac's backup folder, so the restore can be undone from Backups, and stashed as plain copies when the user
    /// wants that, until they say the restore is right.
    func putBack() async {
        guard let opened, let places, stage == .opened else {
            return
        }
        let entries = puttableItems.map(\.entry)
        guard !entries.isEmpty else {
            return
        }
        stage = .working
        problem = nil
        do {
            let stashes = model.stashesReplacedFiles
            let stashFolder = stashes ? model.settings.stashFolder : nil
            let access = try FolderAccess.open([places.backupFolder] + places.folders + [stashFolder].compactMap { $0 })
            defer { access.close() }
            let snapshotFolder = try places.snapshotFolder(access)
            // Compared again: a file may have changed or appeared since the backup was opened, and is saved then too.
            let reachable = places.folders.compactMap { access.url(for: $0.id) }
            let items = RestoreItem.compare(entries, home: Home.url, reachable: reachable)
            let replaced = items.filter { $0.state != .missing }.map(\.location)
            let record = try await BackupRunner(age: tool).saveExact(
                replaced,
                home: Home.url,
                snapshotFolder: snapshotFolder,
                recipient: opened.recipient,
                date: Date()
            )
            if let record {
                model.rememberBeforeRestore(record)
            }
            let changed = items.filter { $0.state == .changed }.map(\.location)
            var check: RestoreCheck.ID?
            if stashes, !changed.isEmpty {
                check = try model.checks.stash(
                    changed,
                    backup: opened.snapshot.date,
                    folders: places.folders,
                    access: access
                )
            }
            let written = try Restorer.putBack(items)
            finish(.putBack(files: written, savedFirst: record != nil, check: check))
            // The snapshot just saved joins the list.
            reload()
        } catch {
            logger.error("A restore failed: \(String(describing: error), privacy: .private)")
            problem = ErrorText.of(error)
            stage = .opened
        }
    }

    /// Copies the ticked files into a new folder inside `parent`, under their paths from the home folder, and
    /// shows it in Finder. Nothing on this Mac is replaced.
    func copy(into parent: URL) {
        guard let opened, stage == .opened else {
            return
        }
        let entries = tickedItems.map(\.entry)
        guard !entries.isEmpty else {
            return
        }
        problem = nil
        do {
            let folder = try Restorer.copy(entries, into: parent, date: opened.snapshot.date)
            model.leaveOutRestoreFolder(folder)
            NSWorkspace.shared.activateFileViewerSelecting([folder])
            finish(.copied(files: entries.count, folder: folder))
        } catch {
            problem = ErrorText.of(error)
        }
    }

    private func finish(_ outcome: Outcome) {
        opened = nil
        ticked = []
        let brought: Int
        switch outcome {
        case .putBack(let files, _, _), .copied(let files, _):
            brought = files
        }
        asksForSupport = brought > 0 && model.shouldAskForSupport
        if asksForSupport {
            model.askedForSupport()
        }
        stage = .done(outcome)
    }
}
