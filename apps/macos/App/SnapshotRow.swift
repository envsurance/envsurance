// apps/macos/App/SnapshotRow.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One backup in the list: when it was saved, how many files it holds when this Mac knows, and its size.
struct SnapshotRow: View {
    let snapshot: SnapshotFile
    let record: BackupRecord?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(snapshot.date, format: .dateTime.year().month(.abbreviated).day().hour().minute())
                .fontWeight(.medium)
            HStack(spacing: 6) {
                if record?.isBeforeRestore == true {
                    Text("Before a restore")
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.secondary.opacity(0.15)))
                }
                if let record {
                    Text("^[\(record.files) file](inflect: true)")
                }
                Text(Int64(snapshot.bytes), format: .byteCount(style: .file))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
