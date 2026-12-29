// apps/macos/App/Panels.swift (envsurance)
import AppKit
import UniformTypeIdentifiers

/// The system's open and save panels, and the alerts that go with them. A folder or file the user picks in a
/// panel is one the sandbox lets the app reach, which is the only way the app reaches anything outside its
/// container.
enum Panels {
    /// Folders to watch, or nothing when the user cancels.
    static func chooseFolders() -> [URL] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.prompt = String(localized: "Add")
        panel.message = String(localized: "Choose the folders that hold your repos.")
        panel.directoryURL = Home.url
        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.urls : []
    }

    /// The folder snapshots go into, opening at `start` inside the home folder, or nil when the user cancels.
    static func chooseDestination(start: String?, message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Use This Folder")
        panel.message = message
        if let start {
            panel.directoryURL = Home.url.appending(path: start, directoryHint: .isDirectory)
        }
        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// The folder that holds earlier backups, for setup's restore, or nil when the user cancels.
    static func chooseBackupFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = String(localized: "Use This Folder")
        panel.message = String(localized: "Choose the folder that holds your Envsurance folder.")
        panel.directoryURL = Home.url
        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Where a restore makes its new folder, or nil when the user cancels. The panel can make a folder too.
    static func chooseRestoreFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Restore Here")
        panel.message = String(localized: """
            Envsurance makes a new folder here for the restored files. Pick a place that doesn't sync to the cloud.
            """)
        panel.directoryURL = Home.url.appending(path: "Downloads", directoryHint: .isDirectory)
        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// The folder a restore stashes the files it replaces in, or nil when the user cancels. The panel can make one.
    static func chooseStashFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Stash Here")
        panel.message = String(localized: """
            Choose or make a folder for the files a restore replaces. Pick a place that doesn't sync to the cloud.
            """)
        panel.directoryURL = Home.url
        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Where to save the policy PDF, or nil when the user cancels. It opens in Downloads, away from the backups. The
    /// file is named after its key, so the policy of a new key never takes the place of the one before.
    static func savePolicy(ofKeyNamed name: String) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = String(localized: "\(name) policy.pdf")
        panel.canCreateDirectories = true
        panel.message = String(localized: """
            Keep your policy apart from your backups: print it or keep it offline, then delete this file.
            """)
        panel.directoryURL = Home.url.appending(path: "Downloads", directoryHint: .isDirectory)
        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Asks before restored files go into a folder that syncs. True when the user restores there anyway.
    static func confirmSyncedRestore() -> Bool {
        confirm(
            title: "This folder syncs to the cloud",
            detail: """
                Restored files are not encrypted, so they would be uploaded as they are. Choose a folder that \
                doesn't sync, or restore here anyway.
                """,
            anyway: "Restore Here Anyway"
        )
    }

    /// Asks before stashed copies go into a folder that syncs. True when the user stashes them there anyway.
    static func confirmSyncedStash() -> Bool {
        confirm(
            title: "This folder syncs to the cloud",
            detail: """
                Stashed copies are not encrypted, so they would be uploaded as they are. Choose a folder that \
                doesn't sync, or stash them here anyway.
                """,
            anyway: "Stash Here Anyway"
        )
    }

    /// Asks before the policy goes into a folder that syncs. True when the user saves it there anyway.
    static func confirmSyncedPolicy() -> Bool {
        confirm(
            title: "This folder syncs to the cloud",
            detail: """
                Your policy holds your key, so a copy here would be uploaded with it. Choose a place that doesn't \
                sync, such as Downloads, then print the policy or keep it offline.
                """,
            anyway: "Save Here Anyway"
        )
    }

    /// An alert whose first button, the default, goes back to the panel, and whose second goes on.
    private static func confirm(
        title: LocalizedStringResource,
        detail: LocalizedStringResource,
        anyway: LocalizedStringResource
    ) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: title)
        alert.informativeText = String(localized: detail)
        alert.addButton(withTitle: String(localized: "Choose Another Place"))
        alert.addButton(withTitle: String(localized: anyway))
        NSApplication.shared.activate()
        return alert.runModal() == .alertSecondButtonReturn
    }
}
