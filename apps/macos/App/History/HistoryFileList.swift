// apps/macos/App/History/HistoryFileList.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The left side of Backups while it shows files: every file the backups hold, the one that changed last first, with
/// a field to find one, and which Mac's backups they are when the folder holds several.
struct HistoryFileList: View {
    @Bindable var history: HistoryModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if history.macs.count > 1 {
                Picker("Backups of", selection: Binding(get: { history.mac ?? "" }, set: { history.choose(mac: $0) })) {
                    ForEach(history.macs, id: \.self) { mac in
                        Text(verbatim: mac).tag(mac)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            if history.stage == .opened {
                TextField("Find a file", text: $history.search)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                List(
                    history.files,
                    selection: Binding(get: { history.selectedID }, set: { history.choose(file: $0) })
                ) { file in
                    HistoryFileRow(file: file)
                }
                .listStyle(.sidebar)
                note
            } else {
                Text("Open your backups to list their files.")
                    .foregroundStyle(.secondary)
                    .padding(16)
                Spacer()
            }
        }
    }

    /// How many backups the history is made of, and how many are not part of it.
    @ViewBuilder
    private var note: some View {
        if let reading = history.reading {
            VStack(alignment: .leading, spacing: 4) {
                Text("^[\(reading.opened) backup](inflect: true) opened")
                if history.newer > 0 {
                    Text("Saved since you opened these: ^[\(history.newer) backup](inflect: true).")
                    Button("Open Again…") {
                        history.choose(mac: history.mac)
                    }
                    .buttonStyle(.link)
                }
                if reading.withOtherKey > 0 {
                    Text("Not shown: ^[\(reading.withOtherKey) backup](inflect: true) made with another key.")
                    Button("Open With That Key…") {
                        history.choose(mac: history.mac)
                    }
                    .buttonStyle(.link)
                }
                if reading.unreadable > 0 {
                    Text("""
                        Not shown: ^[\(reading.unreadable) backup](inflect: true) Envsurance couldn't read. If they're \
                        in the cloud, check that they're downloaded.
                        """)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
        }
    }
}
