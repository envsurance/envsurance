// apps/macos/App/History/HistoryFileRow.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One file in the list: its name, the folder it is in, and how many versions of it the backups hold.
struct HistoryFileRow: View {
    let file: FileHistory

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: file.fileName)
                .fontWeight(.medium)
            Text(verbatim: folder)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("^[\(file.versions.count) version](inflect: true)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    /// The folder the file is in on this Mac, from the home folder.
    private var folder: String {
        Home.display(file.location(home: Home.url).deletingLastPathComponent().path(percentEncoded: false))
    }
}
