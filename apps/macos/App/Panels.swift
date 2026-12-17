// apps/macos/App/Panels.swift (envsurance)
import AppKit
import UniformTypeIdentifiers

/// The system's open and save panels. A folder or file the user picks there is one the sandbox lets the app
/// reach, which is the only way the app reaches anything outside its container.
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

    /// Where to save the policy PDF, or nil when the user cancels.
    static func savePolicy() -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = String(localized: "Envsurance Policy.pdf")
        panel.canCreateDirectories = true
        panel.message = String(localized: "Keep your policy offline, or print it and delete the file.")
        NSApplication.shared.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }
}
