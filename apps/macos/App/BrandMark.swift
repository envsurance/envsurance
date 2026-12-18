// apps/macos/App/BrandMark.swift (envsurance)
import SwiftUI

/// Envsurance's shield, drawn for the app in its asset catalog, at a given height. It replaces Apple's symbols
/// wherever the app shows its own mark, since Apple's symbols may not stand for an app.
struct BrandMark: View {
    let size: CGFloat

    var body: some View {
        Image("Mark")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(height: size)
            .accessibilityHidden(true)
    }
}
