// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/History/TextLines.swift (envsurance)
import Foundation

/// The lines of a file that holds text.
enum TextLines {
    /// The lines of `contents`, or nil when it is not text in UTF-8, such as a certificate store.
    static func of(_ contents: Data) -> [String]? {
        guard !contents.contains(0), let text = String(data: contents, encoding: .utf8) else {
            return nil
        }
        return of(text)
    }

    /// The lines of `text`, with every kind of line break taken alike and none after a last break.
    static func of(_ text: String) -> [String] {
        // Swift reads a carriage return and a line feed as one character, so all three are a single break here.
        var lines = text.split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }
        if lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines.map(String.init)
    }
}
