// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/LoginItemAdvice.swift (envsurance)

/// What the user reads under the switch for opening at login, when there is more to say than on or off. macOS owns that
/// setting: the app asks for a change, and macOS can wait for the user, refuse, or do nothing.
public enum LoginItemAdvice: Sendable, Hashable {
    /// macOS lists the app and waits for the user to allow it there.
    case allow
    /// The entry in macOS's list is another copy's, so only System Settings shows and changes it. `opened` says
    /// whether macOS opened this copy when the user logged in, which shows that the entry works.
    case held(opened: Bool)
    /// This copy is a build of somebody's own, so it doesn't put itself into macOS's list.
    case releaseOnly
    /// macOS changed nothing, for the reason it gave, as a sentence, or without one.
    case refused(String?)

    /// The error macOS answered a change with.
    public struct Refusal: Sendable, Hashable {
        /// The error's number.
        public let code: Int
        /// The error in macOS's words.
        public let words: String

        /// The number of "Operation not permitted", macOS's answer to a copy that isn't the one its entry belongs to.
        static let notPermitted = 1

        /// An error with this number and these words.
        public init(code: Int, words: String) {
            self.code = code
            self.words = words
        }

        /// The words as a sentence of their own: macOS leaves out the period of some.
        var sentence: String? {
            guard let last = words.last(where: { !$0.isWhitespace }) else {
                return nil
            }
            return ".!?".contains(last) ? words : words + "."
        }
    }
}
