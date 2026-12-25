// apps/macos/App/Notifications/Announcer.swift (envsurance)
import EnvsuranceCore
import Foundation
import Observation
import OSLog

/// Tells the user what the checks found: files backed up for the first time, projects that wait, and a backup that
/// failed. It works beside the checks and never holds one up: before the first notification macOS asks the user
/// whether the app may notify them, and that question can stay open for hours. What could not be told is told after a
/// later check, once macOS lets the app.
@Observable
final class Announcer {
    /// Whether macOS lets the app notify the user, when it was last looked at.
    private(set) var access: NotificationAccess = .unknown
    /// Whether macOS waits for the user's answer right now.
    private(set) var isAsking = false
    /// Files backed up for the first time that the user has not been told about.
    @ObservationIgnored private var newFiles: [ArrivedFile] = []
    /// Whether what arrived is being told right now, or waits for the user's answer to macOS.
    @ObservationIgnored private var isTelling = false
    /// The reason of the last failure the user was told, or is about to be, so the same failure is told once.
    @ObservationIgnored private var toldFailure: String?

    private let model: AppModel
    private let logger = Logger(subsystem: "com.envsurance.app", category: "notifications")

    init(model: AppModel) {
        self.model = model
    }

    /// Looks whether macOS lets the app notify the user.
    func refresh() async {
        access = await Notifier.access()
    }

    /// Asks macOS for permission. macOS asks the user the first time, and this waits for the answer.
    @discardableResult
    func ask() async -> Bool {
        isAsking = true
        let isAllowed = await Notifier.requestPermission()
        isAsking = false
        await refresh()
        return isAllowed
    }

    // MARK: Files and projects

    /// Tells the user about `files`, backed up for the first time, and about every group that waits and was not told
    /// yet. While macOS still waits for the user's answer, what arrives joins what is already there.
    func tell(newFiles files: [ArrivedFile]) {
        guard model.settings.notifyAboutArrivals else {
            newFiles = []
            return
        }
        newFiles += files
        guard !isTelling, !newFiles.isEmpty || !untoldGroups.isEmpty else {
            return
        }
        isTelling = true
        Task {
            defer { isTelling = false }
            let isAllowed = await ask()
            let files = newFiles
            newFiles = []
            guard isAllowed else {
                logger.notice("Told nothing of what arrived: macOS doesn't let the app notify the user")
                return
            }
            await post(files)
        }
    }

    /// Posts `files` and the groups that still wait. A group counts as told only once macOS took its notification.
    private func post(_ files: [ArrivedFile]) async {
        var isPosted = files.isEmpty
        if !files.isEmpty {
            isPosted = await Notifier.postNewFiles(files)
        }
        var groups = 0
        for group in untoldGroups {
            if await Notifier.postWaiting(group) {
                groups += 1
                model.update { $0.announcedGroups.insert(group.group.key) }
            }
        }
        let counts = "\(isPosted ? files.count : 0) new files, \(groups) projects or folders that wait"
        logger.notice("Told the user: \(counts, privacy: .public)")
    }

    /// The groups that wait for the user and were not told yet.
    private var untoldGroups: [WaitingGroup] {
        model.waiting.filter { !model.settings.announcedGroups.contains($0.group.key) }
    }

    // MARK: Failures

    /// Tells the user why a backup failed, once for each reason, unless a backup worked by the time macOS lets the
    /// app say so.
    func tell(failure reason: LocalizedStringResource) {
        let words = String(localized: reason)
        guard model.settings.notifyOnFailure, toldFailure != words else {
            return
        }
        toldFailure = words
        Task {
            let isAllowed = await ask()
            guard toldFailure == words else {
                return
            }
            if isAllowed, await Notifier.postBackupFailed(reason) {
                return
            }
            // The next failure tries again.
            toldFailure = nil
        }
    }

    /// Forgets the last failure, as a backup worked: the next failure is told again.
    func backupWorked() {
        toldFailure = nil
    }
}
