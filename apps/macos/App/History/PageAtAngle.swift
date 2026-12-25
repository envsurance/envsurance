// apps/macos/App/History/PageAtAngle.swift (envsurance)
import SwiftUI

/// A page turned around its left edge, the spine of the book: at 0 degrees it lies on the right with its front up, at
/// -180 on the left with its back up. SwiftUI asks for every angle in between while a page turns, so the side that
/// shows changes just as the page stands upright.
struct PageAtAngle<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let front: Front
    let back: Back

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            front
                .opacity(angle > -90 ? 1 : 0)
            back
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(angle > -90 ? 0 : 1)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.35)
    }
}
