// apps/macos/App/History/HistoryFind.swift (envsurance)
import SwiftUI

/// The field that finds a variable or a value. The pages then show only the lines that hold it, and turn only through
/// the changes that touched it. With the switch under it on, the list shows only the files that have such a change.
struct HistoryFind: View {
    let history: HistoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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
            Toggle(isOn: Binding(get: { history.showsOnlyTouched }, set: { on in history.show(onlyTouched: on) })) {
                Text("Only files where it changed")
                    .font(.callout)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!history.isLooking)
        }
    }
}
