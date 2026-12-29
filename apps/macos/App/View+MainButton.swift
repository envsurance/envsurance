// apps/macos/App/View+MainButton.swift (envsurance)
import SwiftUI

extension View {
    /// Draws a button filled, in the brand's green: what a screen, or a part of it, is there for.
    func mainButton() -> some View {
        buttonStyle(.borderedProminent)
            .tint(Theme.fill)
    }
}
