// apps/macos/App/History/HistoryModel.swift (envsurance)
import AuthenticationServices
import EnvsuranceCore
import Observation
import OSLog
import SwiftUI

/// The history of every file in a Mac's backups, from the key to the page that is open. The key is let go as soon as
/// the backups are open, and what they hold lives only in memory, until the window closes.
@Observable
final class HistoryModel {
    /// Where the history is.
    enum Stage: Equatable {
        /// The key is needed to open the backups.
        case locked
        /// The backups are opening, `done` of `all` so far.
        case opening(done: Int, all: Int)
        /// The backups are open: their files are listed.
        case opened
    }

    /// One change of one file: the version at `older` and the one after it.
    private struct Change: Hashable {
        let file: FileHistory.ID
        let older: Int
    }

    /// Whether Backups shows its files' history in place of the list by date.
    var isShown = false
    /// Where the user hands over the key.
    let prompt = KeyPrompt()
    private(set) var stage: Stage = .locked
    /// What the backups gave, once they are open.
    private(set) var reading: HistoryReading?
    /// The public half of the key that opened them, for a restore of one version.
    private(set) var recipient: String?
    /// The Macs with backups here, this Mac first.
    private(set) var macs: [String] = []
    /// The Mac whose backups the history is of.
    private(set) var mac: String?
    /// The file whose history is open.
    private(set) var selectedID: FileHistory.ID?
    /// What the user types to find a file.
    var search = ""
    /// What the user types to find a variable or a value in the file that is open. It stays for the next file.
    private(set) var wanted = ""
    /// Whether the list is to show only the files in which a change touched what the user looks for.
    private(set) var showsOnlyTouched = false
    /// Those files. Nil while the list shows every file: the user didn't ask for less, or looks for nothing.
    private var touched: Set<FileHistory.ID>?
    /// The search for what the user looks for, as far as the file that is open has lines to look through.
    private(set) var lineSearch = LineSearch()
    /// Whether no version of the file holds what the user looks for.
    private(set) var isMissing = false
    /// The changes the pages go through, each by the place of its older version: all of the file's, or only the ones
    /// that touched what the user looks for.
    private(set) var stops: [Int] = []
    /// The place of the older of the two versions that are open.
    private(set) var page = 0
    /// Whether values show. They are hidden again for every file the user opens.
    var showsValues = false

    private var places: RestoreModel.Places?
    private var snapshots: [SnapshotFile] = []
    /// The backups the history that is open was read from.
    private var included: Set<SnapshotFile.ID> = []
    /// The work that opens the backups, stopped when the window closes.
    @ObservationIgnored private var opening: Task<Void, Never>?
    /// The lines of each change that was shown, worked out once.
    @ObservationIgnored private var worked: [Change: LineChanges] = [:]
    private let logger = Logger(subsystem: "com.envsurance.app", category: "history")

    /// The backups of the chosen Mac.
    var chosen: [SnapshotFile] {
        snapshots.filter { $0.mac == mac }
    }

    /// How many of them were saved after the history was opened, so it doesn't show them.
    var newer: Int {
        chosen.filter { !included.contains($0.id) }.count
    }

    /// The files the list shows: the ones whose name matches, and of those, while the list is narrowed, only the ones
    /// in which a change touched what the user looks for.
    var files: [FileHistory] {
        let name = search.trimmingCharacters(in: .whitespaces)
        return (reading?.files ?? []).filter { file in
            (name.isEmpty || file.name.localizedCaseInsensitiveContains(name)) && (touched?.contains(file.id) ?? true)
        }
    }

    /// Whether the list leaves out the files in which no change touched what the user looks for.
    var isNarrowed: Bool {
        touched != nil
    }

    /// Whether there is a variable or a value to look for.
    var isLooking: Bool {
        LineSearch(wanted).isActive
    }

    /// The file whose history is open.
    var selected: FileHistory? {
        reading?.files.first { $0.id == selectedID }
    }

    // MARK: Opening

    /// Takes the list of backups the window read. A history that is open stays open, as every version it shows is
    /// still true; `newer` counts what was saved since.
    func load(places: RestoreModel.Places, snapshots: [SnapshotFile], slots: [KeySlot]) {
        let isSameFolder = places.backupFolder.id == self.places?.backupFolder.id
        self.places = places
        self.snapshots = snapshots
        prompt.slots = slots
        let others = Set(snapshots.map(\.mac)).subtracting([places.macFolderName]).sorted()
        let hasOwn = snapshots.contains { $0.mac == places.macFolderName }
        macs = (hasOwn ? [places.macFolderName] : []) + others
        if !isSameFolder || !(mac.map(macs.contains) ?? false) {
            choose(mac: macs.first)
        }
    }

    /// Goes to the backups of `mac`, which open with a key again.
    func choose(mac: String?) {
        close()
        self.mac = mac
    }

    /// Opens the backups with the key in the field.
    func open() {
        guard stage == .locked, let identity = prompt.typedIdentity() else {
            return
        }
        stage = .opening(done: 0, all: chosen.count)
        opening = Task {
            await open(identity: identity)
        }
    }

    /// Opens the backups with the key a passkey gives.
    func openWithPasskey(using controller: AuthorizationController) {
        guard stage == .locked else {
            return
        }
        stage = .opening(done: 0, all: chosen.count)
        opening = Task {
            let identity = await prompt.passkeyIdentity(using: controller)
            guard !Task.isCancelled else {
                return
            }
            if let identity {
                await open(identity: identity)
            } else {
                stage = .locked
            }
        }
    }

    /// Opens every backup of the chosen Mac in memory, and lets go of the key.
    private func open(identity: String) async {
        guard let places else {
            stage = .locked
            return
        }
        let backups = chosen
        do {
            let access = try FolderAccess.open([places.backupFolder])
            defer { access.close() }
            let tool = AgeTool(folder: Helpers.folder)
            let reader = HistoryReader(opener: SnapshotOpener(age: tool))
            let found = try await reader.read(backups, identity: identity) { done in
                await self.advance(to: done, of: backups.count)
            }
            let half = try await tool.recipient(forPasted: identity)
            try Task.checkCancellation()
            let left = "\(found.withOtherKey) with another key, \(found.unreadable) unreadable"
            let counts = "\(found.opened) opened, \(left)"
            logger.notice("Opened the backups for their history: \(counts, privacy: .public)")
            prompt.accept(identity)
            included = Set(backups.map(\.id))
            reading = found
            recipient = half
            stage = .opened
            choose(file: found.files.first?.id)
        } catch is CancellationError {
            // The window closed, or another Mac was chosen: close() has put everything back.
        } catch {
            guard !Task.isCancelled else {
                return
            }
            logger.error("The backups did not open for their history")
            prompt.problem = ErrorText.of(error)
            stage = .locked
        }
    }

    private func advance(to done: Int, of all: Int) {
        if case .opening = stage, !Task.isCancelled {
            stage = .opening(done: done, all: all)
        }
    }

    /// Lets go of the key and of everything the backups held.
    func close() {
        opening?.cancel()
        opening = nil
        prompt.clear()
        included = []
        reading = nil
        recipient = nil
        search = ""
        worked = [:]
        stage = .locked
        wanted = ""
        showsOnlyTouched = false
        touched = nil
        choose(file: nil)
        findStops()
    }

    // MARK: Pages

    /// Opens a file's history at its latest change, or the latest one that touched what the user looks for, with its
    /// values hidden.
    func choose(file id: FileHistory.ID?) {
        guard id != selectedID else {
            return
        }
        startAtLatest(of: id)
        findStops()
    }

    /// Goes to a file's latest change, with its values hidden.
    private func startAtLatest(of id: FileHistory.ID?) {
        selectedID = id
        showsValues = false
        page = max(0, (selected?.versions.count ?? 0) - 2)
    }

    /// Looks for a variable or a value in the file that is open. The open change stays when it touched it, and
    /// otherwise the latest one that did opens.
    func look(for text: String) {
        wanted = text
        findFiles()
        findStops()
    }

    /// Narrows the list to the files in which a change touched what the user looks for, or shows every file again.
    func show(onlyTouched: Bool) {
        showsOnlyTouched = onlyTouched
        findFiles()
        findStops()
    }

    /// Works out which files the narrowed list shows. The open one stays when it is among them, and otherwise the first
    /// of them opens, the one that changed last.
    private func findFiles() {
        let search = LineSearch(wanted)
        touched = showsOnlyTouched && search.isActive ? search.touched(among: reading?.files ?? []) : nil
        guard let touched, let first = files.first, !(selectedID.map(touched.contains) ?? false) else {
            return
        }
        startAtLatest(of: first.id)
    }

    /// Works out which changes of the open file the pages go through.
    private func findStops() {
        guard let file = selected else {
            lineSearch = LineSearch()
            isMissing = false
            stops = []
            return
        }
        lineSearch = file.hasLines ? LineSearch(wanted) : LineSearch()
        let found = lineSearch.look(through: file)
        isMissing = !found.isThere
        stops = found.changes
        if !stops.contains(page) {
            page = stops.last ?? max(0, file.versions.count - 2)
        }
    }

    /// The page `step` pages from the open one: -1 for the older one, 1 for the newer. Nil when there is none.
    func neighbor(_ step: Int) -> Int? {
        guard let open = stops.firstIndex(of: page), stops.indices.contains(open + step) else {
            return nil
        }
        return stops[open + step]
    }

    /// Opens the page `step` pages from the open one of `file`, unless another file is open by now.
    func turn(_ step: Int, in file: FileHistory.ID) {
        if file == selectedID, let next = neighbor(step) {
            page = next
        }
    }

    /// What changed between version `older` of `file` and the one after it.
    func changes(after older: Int, in file: FileHistory) -> LineChanges {
        let change = Change(file: file.id, older: older)
        if let known = worked[change] {
            return known
        }
        let found = LineChanges(from: file.versions[older].lines ?? [], to: file.versions[older + 1].lines ?? [])
        worked[change] = found
        return found
    }
}
