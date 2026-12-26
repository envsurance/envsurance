// apps/macos/App/History/TurningPage.swift (envsurance)
import SwiftUI

/// A page on its way over the spine, from right to left for a newer one and back for an older one. It starts to turn
/// when it appears, and says when it has landed.
struct TurningPage<Front: View, Back: View>: View {
    let isForward: Bool
    let front: Front
    let back: Back
    let landed: () -> Void
    @State private var angle: Double

    /// A page that shows `front` while it lies on the right and `back` once it lies on the left.
    init(isForward: Bool, front: Front, back: Back, landed: @escaping () -> Void) {
        self.isForward = isForward
        self.front = front
        self.back = back
        self.landed = landed
        _angle = State(initialValue: isForward ? 0 : -180)
    }

    var body: some View {
        PageAtAngle(angle: angle, front: front, back: back)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7)) {
                    angle = isForward ? -180 : 0
                } completion: {
                    landed()
                }
            }
    }
}
