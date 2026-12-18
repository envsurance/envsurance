// apps/macos/App/WaitingText.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The words for a project or folder that waits for the user, in the menu and in Backups.
enum WaitingText {
    /// What it is and how many files it holds, such as "New project api: 2 files".
    static func title(_ waiting: WaitingGroup) -> Text {
        if waiting.group.isProject {
            return Text("New project \(waiting.name): ^[\(waiting.files) file](inflect: true)")
        }
        if waiting.group.path.isEmpty {
            return Text("New in \(waiting.name): ^[\(waiting.files) file](inflect: true)")
        }
        return Text("New folder \(waiting.name): ^[\(waiting.files) file](inflect: true)")
    }
}
