// apps/macos/App/RestoreFileRow.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// One file of an opened backup: its checkbox, its name and folder, and how it compares with this Mac.
struct RestoreFileRow: View {
    let item: RestoreItem
    @Binding var isTicked: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle(isOn: $isTicked) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.location.lastPathComponent)
                    Text(verbatim: Home.display(item.location.deletingLastPathComponent().path(percentEncoded: false)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .toggleStyle(.checkbox)
            Spacer()
            Text(stateWords)
                .font(.caption)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(stateColor.opacity(0.15)))
        }
        .accessibilityValue(Text(stateWords))
    }

    private var stateWords: LocalizedStringResource {
        switch item.state {
        case .same:
            return "Same as on this Mac"
        case .changed:
            return "Changed on this Mac"
        case .missing:
            return "Missing on this Mac"
        case .noAccess:
            return "Outside your folders"
        }
    }

    private var stateColor: Color {
        switch item.state {
        case .same:
            return .secondary
        case .changed:
            return .orange
        case .missing:
            return Theme.brand
        case .noAccess:
            return .secondary
        }
    }
}
