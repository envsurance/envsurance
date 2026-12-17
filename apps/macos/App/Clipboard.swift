// apps/macos/App/Clipboard.swift (envsurance)
import AppKit
import EnvsuranceCore

/// The clipboard, for the key. A copy is marked concealed, the convention clipboard managers and password
/// tools follow to keep a secret out of their history, and the app clears it once the key is confirmed.
enum Clipboard {
    private static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    static func copySecret(_ text: String) {
        let board = NSPasteboard.general
        board.declareTypes([.string, concealed], owner: nil)
        board.setString(text, forType: .string)
        board.setData(Data(), forType: concealed)
    }

    static var text: String? {
        NSPasteboard.general.string(forType: .string)
    }

    /// Clears the clipboard when it still holds `identity`, and says whether it did. Anything else the user
    /// copied since stays.
    static func clear(ifHolding identity: String) -> Bool {
        guard let current = text, AgeFormat.identity(from: current) == identity else {
            return false
        }
        NSPasteboard.general.clearContents()
        return true
    }
}
