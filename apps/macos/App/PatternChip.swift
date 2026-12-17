// apps/macos/App/PatternChip.swift (envsurance)
import SwiftUI

/// One of the user's own patterns, with how many files it finds and a button to remove it.
struct PatternChip: View {
    let pattern: String
    let count: Int?
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: pattern)
                .font(.callout.monospaced())
            if let count {
                Text("\(count) found")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text("Remove \(pattern)"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.secondary.opacity(0.12)))
    }
}
