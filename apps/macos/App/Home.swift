// apps/macos/App/Home.swift (envsurance)
import Foundation

/// The user's home folder. Inside the sandbox FileManager names the container's home, so the real one comes
/// from the user's account record.
enum Home {
    static let url: URL = {
        if let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir {
            return URL(filePath: String(cString: directory), directoryHint: .isDirectory)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }()

    /// A path as the app shows it: inside the home folder it starts with `~`.
    static func display(_ path: String) -> String {
        var home = url.path(percentEncoded: false)
        if home.hasSuffix("/") {
            home.removeLast()
        }
        var shown = path
        if shown.count > 1, shown.hasSuffix("/") {
            shown.removeLast()
        }
        if shown == home {
            return "~"
        }
        if shown.hasPrefix(home + "/") {
            return "~" + shown.dropFirst(home.count)
        }
        return shown
    }
}
