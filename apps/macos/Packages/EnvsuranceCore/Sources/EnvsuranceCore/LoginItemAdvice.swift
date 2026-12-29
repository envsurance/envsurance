// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/LoginItemAdvice.swift (envsurance)

/// What the user does next when macOS didn't change whether the app opens at login. macOS owns that setting: the app
/// asks for a change, and macOS can wait for the user, refuse, or do nothing.
public enum LoginItemAdvice: Sendable, Hashable {
    /// macOS lists the app and waits for the user to allow it there.
    case allow
    /// macOS doesn't let this copy of the app into its list. It answers so when the list holds the app already, added
    /// by the user or by another copy, such as an earlier one with another signature. The user takes that entry out,
    /// or leaves it: macOS opens the app for it.
    case notLetIn
    /// macOS changed nothing, for the reason it gave, as a sentence, or without one.
    case refused(String?)

    /// Whether macOS opens the app at login.
    public enum State: Sendable, Hashable {
        case on
        case off
        /// The app is in macOS's list, and the user switched it off there or has not allowed it yet.
        case waits
    }

    /// The error macOS answered a change with.
    public struct Refusal: Sendable, Hashable {
        /// The error's number.
        public let code: Int
        /// The error in macOS's words.
        public let words: String

        /// The number of "Operation not permitted".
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

    /// The advice for what macOS says of the app, before the user has asked for anything.
    public static func standing(for state: State) -> LoginItemAdvice? {
        state == .waits ? .allow : nil
    }

    /// The advice after the user asked for `on`, with what macOS says of the app since, and its error if it gave one.
    /// Nil when macOS did what was asked, whatever it answered.
    public static func after(asking on: Bool, state: State, refusal: Refusal?) -> LoginItemAdvice? {
        switch (on, state) {
        case (true, .on), (false, .off), (false, .waits):
            return nil
        case (true, .waits):
            return .allow
        case (true, .off):
            return refusal?.code == Refusal.notPermitted ? .notLetIn : .refused(refusal?.sentence)
        case (false, .on):
            return .refused(refusal?.sentence)
        }
    }
}
