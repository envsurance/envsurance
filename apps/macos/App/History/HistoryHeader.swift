// apps/macos/App/History/HistoryHeader.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// What stands over the pages: the file that is open, and the field that finds a variable or a value. It stays where it
/// is while the book under it changes to another file, so the field keeps the cursor when what is typed opens one.
struct HistoryHeader: View {
    let history: HistoryModel

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if let file = history.selected {
                title(of: file)
            }
            Spacer(minLength: 0)
            HistoryFind(history: history)
                .frame(width: 270)
        }
    }

    private func title(of file: FileHistory) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: file.fileName)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: Home.display(file.location(home: Home.url).path(percentEncoded: false)))
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }
}
