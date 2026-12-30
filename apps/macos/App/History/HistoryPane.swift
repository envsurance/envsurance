// apps/macos/App/History/HistoryPane.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The right side of Backups while it shows files: the key that opens the backups, then the history of the chosen
/// file as a book.
struct HistoryPane: View {
    @Bindable var history: HistoryModel
    /// Takes a version into a restore.
    let restore: (FileVersion) -> Void

    var body: some View {
        switch history.stage {
        case .locked, .opening:
            if history.chosen.isEmpty {
                ContentUnavailableView {
                    Label("No Backups Yet", systemImage: "book")
                } description: {
                    Text("Once this folder holds backups, you can see here how each file changed.")
                }
            } else {
                HistoryUnlock(history: history)
            }
        case .opened:
            VStack(alignment: .leading, spacing: 12) {
                HistoryHeader(history: history)
                if let file = history.selected {
                    // A new book for each file, so a page in the air never lands in another file's.
                    HistoryBook(history: history, file: file, restore: restore)
                        .id(file.id)
                } else {
                    ContentUnavailableView {
                        Label("Choose a File", systemImage: "book")
                    } description: {
                        Text("Pick a file on the left to turn through its versions.")
                    }
                }
            }
            .padding(24)
        }
    }
}
