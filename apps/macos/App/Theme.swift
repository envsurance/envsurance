// apps/macos/App/Theme.swift (envsurance)
import SwiftUI

/// The brand's green, from the asset catalog, where each color has one value for light appearance and one for dark.
/// Text keeps the system's colors, so it reads in both.
enum Theme {
    /// For accents, and for the words of ordinary buttons and links: the tint of every window. Its value for dark
    /// appearance is light enough to read on a dark window.
    static let brand = Color("Brand")
    /// For what carries white words or a white sign: a filled button, the open side of a switch between two views, the
    /// current step. Its value for dark appearance is dark enough for them.
    static let fill = Color("BrandFill")
}
