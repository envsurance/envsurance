// apps/macos/App/WaitingList.swift (envsurance)
import EnvsuranceCore
import SwiftUI

/// The projects and folders that wait for the user, each with Include and Leave Out, at the top of Backups.
struct WaitingList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Waiting for you")
                .font(.headline)
            Text("Their files stay out of your backups until you decide.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(model.waiting) { waiting in
                HStack(spacing: 10) {
                    Image(systemName: waiting.group.isProject ? "shippingbox" : "folder")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    WaitingText.title(waiting)
                    Spacer()
                    Button("Leave Out") {
                        Task {
                            await model.decide(groupKey: waiting.group.key, include: false)
                        }
                    }
                    Button("Include") {
                        Task {
                            await model.decide(groupKey: waiting.group.key, include: true)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brand.opacity(0.08))
    }
}
