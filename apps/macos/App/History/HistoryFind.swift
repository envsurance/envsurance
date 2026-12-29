// apps/macos/App/History/HistoryFind.swift (envsurance)
import SwiftUI

/// The field over the pages of a file that finds a variable or a value in them. The pages then show only the lines that
/// hold it, and turn only through the changes that touched it.
struct HistoryFind: View {
    let history: HistoryModel

    var body: some View {
        HStack(spacing: 6) {
            TextField(
                "Find a variable or value",
                text: Binding(get: { history.wanted }, set: { text in history.look(for: text) })
            )
            .textFieldStyle(.roundedBorder)
            Button {
                history.look(for: "")
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("Clear"))
            .disabled(history.wanted.isEmpty)
        }
    }
}
