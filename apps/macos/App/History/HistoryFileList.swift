// apps/macos/App/History/HistoryFileList.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The left side of Backups while it shows files: every file the backups hold, the one that changed last first, with
/// a field to find one, and which Mac's backups they are when the folder holds several. The search on the right can
/// narrow it to the files in which what the user looks for changed.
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
                if history.isNarrowed {
                    narrowed
                }
                List(
                    history.files,
                    selection: Binding(
                        get: { history.selectedID },
                        set: { picked in
                            // A list that runs empty, or a click beside its rows, picks nothing. The open file stays.
                            if let picked {
                                history.choose(file: picked)
                            }
                        }
                    )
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

    /// That the list leaves files out, and the way back to all of them.
    private var narrowed: some View {
        VStack(alignment: .leading, spacing: 4) {
            if history.files.isEmpty {
                Text("No file has a change to what you look for.")
            } else {
                Text("^[\(history.files.count) file](inflect: true) with a change to what you look for")
            }
            Button("Show All Files") {
                history.show(onlyTouched: false)
            }
            .buttonStyle(.link)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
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
