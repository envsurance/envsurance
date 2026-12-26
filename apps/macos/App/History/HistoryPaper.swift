// apps/macos/App/History/HistoryPaper.swift (envsurance)
import SwiftUI

/// The paper of a page: rounded on its outer side, straight at the spine.
struct HistoryPaper: View {
    let side: HistoryPage.Side

    var body: some View {
        ZStack {
            shape.fill(Color(nsColor: .textBackgroundColor))
            shape.strokeBorder(Color(nsColor: .separatorColor))
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: side == .before ? 10 : 0,
            bottomLeadingRadius: side == .before ? 10 : 0,
            bottomTrailingRadius: side == .after ? 10 : 0,
            topTrailingRadius: side == .after ? 10 : 0
        )
    }
}
