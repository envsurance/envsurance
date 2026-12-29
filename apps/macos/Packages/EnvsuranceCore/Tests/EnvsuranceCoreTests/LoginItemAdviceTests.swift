// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/LoginItemAdviceTests.swift (envsurance)
import Testing

@testable import EnvsuranceCore

/// What the switch for opening at login tells the user, for every answer macOS can give.
@Suite("Opening at login")
struct LoginItemAdviceTests {
    private let notPermitted = LoginItemAdvice.Refusal(
        code: 1,
        words: "The operation couldn’t be completed. Operation not permitted"
    )

    @Test("There is nothing to say when macOS did what was asked, even with an error")
    func done() {
        #expect(LoginItemAdvice.after(asking: true, state: .on, refusal: nil) == nil)
        #expect(LoginItemAdvice.after(asking: true, state: .on, refusal: notPermitted) == nil)
        #expect(LoginItemAdvice.after(asking: false, state: .off, refusal: notPermitted) == nil)
        #expect(LoginItemAdvice.after(asking: false, state: .waits, refusal: nil) == nil)
    }

    @Test("An app macOS lists but keeps switched off waits for the user, with the same error")
    func waits() {
        #expect(LoginItemAdvice.after(asking: true, state: .waits, refusal: notPermitted) == .allow)
        #expect(LoginItemAdvice.after(asking: true, state: .waits, refusal: nil) == .allow)
    }

    @Test("Not permitted, for an app macOS says is off, means its list holds the app already")
    func notLetIn() {
        #expect(LoginItemAdvice.after(asking: true, state: .off, refusal: notPermitted) == .notLetIn)
    }

    @Test("Before the user asks for anything, only an app that waits for them has advice")
    func standing() {
        #expect(LoginItemAdvice.standing(for: .waits) == .allow)
        #expect(LoginItemAdvice.standing(for: .on) == nil)
        #expect(LoginItemAdvice.standing(for: .off) == nil)
    }

    @Test("Any other refusal is told in macOS's words, as a sentence")
    func refused() {
        let signature = LoginItemAdvice.Refusal(code: 3, words: "The code signature is not valid")
        #expect(
            LoginItemAdvice.after(asking: true, state: .off, refusal: signature)
                == .refused("The code signature is not valid.")
        )
        let whole = LoginItemAdvice.Refusal(code: 9, words: "macOS is busy. ")
        #expect(LoginItemAdvice.after(asking: false, state: .on, refusal: whole) == .refused("macOS is busy. "))
        #expect(LoginItemAdvice.after(asking: true, state: .off, refusal: nil) == .refused(nil))
        let silent = LoginItemAdvice.Refusal(code: 9, words: " ")
        #expect(LoginItemAdvice.after(asking: true, state: .off, refusal: silent) == .refused(nil))
    }
}
