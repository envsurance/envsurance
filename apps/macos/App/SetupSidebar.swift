// apps/macos/App/SetupSidebar.swift (envsurance)
import SwiftUI

/// The list of steps down the left of the setup window, the current one marked.
struct SetupSidebar: View {
    let current: SetupStep

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(Theme.brand)
                    .accessibilityHidden(true)
                Text("Envsurance")
                    .font(.headline)
            }
            .padding(.bottom, 24)
            ForEach(SetupStep.allCases) { step in
                row(step)
            }
            Spacer()
            Text("Free and open source. Made by Niche Nudge.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(width: 220, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.secondary.opacity(0.06))
    }

    private func row(_ step: SetupStep) -> some View {
        let done = step.rawValue < current.rawValue
        let here = step == current
        return HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(here ? Theme.brand : (done ? Theme.brand.opacity(0.25) : Color.secondary.opacity(0.15)))
                    .frame(width: 22, height: 22)
                if done {
                    Image(systemName: "checkmark")
                        .font(.caption.bold())
                        .foregroundStyle(Theme.brand)
                } else {
                    Text(verbatim: String(step.rawValue))
                        .font(.caption.bold())
                        .foregroundStyle(here ? Color.white : Color.secondary)
                }
            }
            .accessibilityHidden(true)
            Text(step.title)
                .fontWeight(here ? .semibold : .regular)
                .foregroundStyle(step.rawValue > current.rawValue ? Color.secondary : Color.primary)
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(here ? .isSelected : [])
    }
}
