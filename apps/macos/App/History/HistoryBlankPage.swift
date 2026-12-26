// apps/macos/App/History/HistoryBlankPage.swift (envsurance)
import SwiftUI

/// The left page of a file whose backups hold a single version: there is nothing before it.
struct HistoryBlankPage: View {
    var body: some View {
        Text("No earlier version. When this file changes, the next backup adds a page here.")
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(HistoryPaper(side: .before))
    }
}
