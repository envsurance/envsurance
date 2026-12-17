// apps/macos/App/PlanEditor.swift (envsurance)
import EnvsuranceCore
import Foundation
import Observation

/// The choices that setup's steps 2 to 5 make, and the Settings window changes later: the folders, what to
/// back up, what to leave out, where and when. It scans the folders to show counts as the user chooses.
@Observable
final class PlanEditor {
    var folders: [PickedFolder]
    var selection: Selection
    var leftOut: [LeftOut]
    var destination: Destination?
    var schedule: Schedule
    /// Whether the user has ticked or unticked a group. Until then a scan ticks the groups it finds.
    private(set) var presetsTouched: Bool

    /// The last scan, made with every group ticked so each can show its count.
    private(set) var scan: ScanResult?
    /// The folders that scan reached, with their ids.
    private(set) var roots: [WatchedRoot] = []
    private(set) var isScanning = false
    private(set) var problem: LocalizedStringResource?
    private var scanNumber = 0

    /// An editor holding what the settings hold.
    init(settings: Settings) {
        folders = settings.folders
        selection = settings.selection
        leftOut = settings.leftOut
        destination = settings.destination
        schedule = settings.schedule
        presetsTouched = settings.setupComplete || !settings.selection.presetIDs.isEmpty
    }

    /// What the editor holds, as one value: it changes whenever anything the user chose changes.
    var choices: Choices {
        Choices(folders: folders, selection: selection, leftOut: leftOut, destination: destination, schedule: schedule)
    }

    /// The choices together, for noticing a change.
    struct Choices: Hashable {
        let folders: [PickedFolder]
        let selection: Selection
        let leftOut: [LeftOut]
        let destination: Destination?
        let schedule: Schedule
    }

    // MARK: Counts

    /// How many projects a watched folder holds, once a scan has run.
    func projectCount(in folder: PickedFolder) -> Int? {
        guard let scan, let root = roots.first(where: { $0.id == folder.id }) else {
            return nil
        }
        return scan.projects.filter { $0.root == root.url }.count
    }

    /// How many projects all the watched folders hold, once a scan has run.
    var projectCount: Int? {
        scan?.projects.count
    }

    /// How many files a group would back up on its own.
    func count(of preset: Preset) -> Int? {
        scan.map { selection.count(of: preset.patterns, in: $0.files) }
    }

    /// How many files one of the user's patterns would back up on its own.
    func count(ofPattern pattern: String) -> Int? {
        scan.map { selection.count(of: [pattern], in: $0.files) }
    }

    /// How many files the selection backs up, before anything is left out.
    var selectedCount: Int? {
        scan.map { selection.filter($0).files.count }
    }

    /// The tree and the counts of Leave out.
    var plan: BackupPlan? {
        scan.map { BackupPlan(scan: selection.filter($0), roots: roots, leftOut: leftOut) }
    }

    // MARK: Changes

    /// Adds folders the user picked or dropped, each once.
    func add(_ urls: [URL]) {
        problem = nil
        for url in urls {
            let path = url.path(percentEncoded: false)
            guard !folders.contains(where: { Home.display($0.path) == Home.display(path) }) else {
                continue
            }
            do {
                folders.append(try FolderAccess.bookmark(for: url))
            } catch {
                problem = ErrorText.of(error)
            }
        }
        startScan()
    }

    func remove(_ folder: PickedFolder) {
        folders.removeAll { $0.id == folder.id }
        leftOut.removeAll { $0.folderID == folder.id }
        startScan()
    }

    func isTicked(_ preset: Preset) -> Bool {
        selection.presetIDs.contains(preset.id)
    }

    func setTicked(_ preset: Preset, _ ticked: Bool) {
        presetsTouched = true
        if ticked {
            selection.presetIDs = Presets.all.map(\.id).filter { $0 == preset.id || selection.presetIDs.contains($0) }
        } else {
            selection.presetIDs.removeAll { $0 == preset.id }
        }
    }

    /// Adds a pattern of the user's. Returns false when there is nothing to add.
    @discardableResult
    func addPattern(_ typed: String) -> Bool {
        guard let pattern = Selection.cleaned(pattern: typed), !selection.patterns.contains(pattern) else {
            return false
        }
        selection.patterns.append(pattern)
        startScan()
        return true
    }

    func removePattern(_ pattern: String) {
        selection.patterns.removeAll { $0 == pattern }
        startScan()
    }

    /// Sets what is always skipped on top of the built-in list, from text with one item per line.
    func setSkips(from text: String) {
        var skips: [String] = []
        for line in text.split(whereSeparator: \.isNewline) {
            if let skip = Selection.cleaned(skip: String(line)), !skips.contains(skip) {
                skips.append(skip)
            }
        }
        selection.skips = skips
        startScan()
    }

    /// Ticks or unticks a row under Leave out.
    func toggle(_ node: PlanNode) {
        guard !node.isLockedByParent else {
            return
        }
        leftOut = LeftOut.toggled(leftOut, folderID: node.folderID, path: node.path, include: node.state != .included)
    }

    // MARK: Scanning

    /// Scans again in the background. A newer scan replaces an older one that has not finished.
    func startScan() {
        Task {
            await rescan()
        }
    }

    func rescan() async {
        scanNumber += 1
        let number = scanNumber
        isScanning = true
        let folders = self.folders
        let rules = selection.everything.rules
        do {
            let access = try FolderAccess.open(folders)
            defer { access.close() }
            let reached = folders.compactMap { folder in
                access.url(for: folder.id).map { WatchedRoot(id: folder.id, url: $0) }
            }
            let result = try await FileScanner(rules: rules).scanInBackground(reached.map(\.url))
            guard number == scanNumber else {
                return
            }
            roots = reached
            scan = result
            if !presetsTouched {
                let found = Presets.all.filter { selection.count(of: $0.patterns, in: result.files) > 0 }.map(\.id)
                selection.presetIDs = found.isEmpty ? ["env"] : found
            }
        } catch {
            guard number == scanNumber else {
                return
            }
            scan = nil
            problem = ErrorText.of(error)
        }
        isScanning = false
    }
}
