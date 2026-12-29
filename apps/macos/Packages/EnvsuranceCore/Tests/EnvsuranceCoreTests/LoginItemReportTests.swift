// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/LoginItemReportTests.swift (envsurance)
import Testing

@testable import EnvsuranceCore

/// What the app shows for opening at login, for every answer macOS can give and every kind of copy.
@Suite("Opening at login")
struct LoginItemReportTests {
    private let notPermitted = LoginItemAdvice.Refusal(
        code: 1,
        words: "The operation couldn’t be completed. Operation not permitted"
    )

    private func report(_ answer: LoginItemReport.Answer, isHeld: Bool = false, isRelease: Bool = true)
        -> LoginItemReport {
        LoginItemReport(answer: answer, isHeld: isHeld, isRelease: isRelease)
    }

    @Test("A release has a switch that shows what macOS says, with nothing else to read")
    func plain() {
        #expect(report(.off).control == .toggle(isOn: false))
        #expect(report(.off).advice == nil)
        #expect(report(.on).control == .toggle(isOn: true))
        #expect(report(.on).advice == nil)
    }

    @Test("There is nothing to say when macOS did what was asked, even with an error")
    func done() {
        var item = report(.off)
        item.asked(for: true, now: .on, refusal: notPermitted)
        #expect(item.control == .toggle(isOn: true))
        #expect(item.advice == nil)
        item.asked(for: false, now: .off, refusal: notPermitted)
        #expect(item.control == .toggle(isOn: false))
        #expect(item.advice == nil)
    }

    @Test("An app macOS lists but keeps switched off waits for the user, with the same error")
    func waits() {
        #expect(report(.waits).advice == .allow)
        var item = report(.off)
        item.asked(for: true, now: .waits, refusal: notPermitted)
        #expect(item.control == .toggle(isOn: false))
        #expect(item.advice == .allow)
        #expect(!item.isHeld)
    }

    @Test("Not permitted, for an app macOS says is off: the entry is another copy's, and no switch says off")
    func held() {
        var item = report(.off)
        #expect(!item.canTryAgain)
        item.asked(for: true, now: .off, refusal: notPermitted)
        #expect(item.isHeld)
        #expect(item.control == .elsewhere)
        #expect(item.advice == .held(opened: false))
        #expect(item.canTryAgain)
        // The next launch knows it still.
        let next = report(.off, isHeld: item.isHeld)
        #expect(next.control == .elsewhere)
        #expect(next.advice == .held(opened: false))
    }

    @Test("Once macOS answers for this copy again, its switch is back")
    func freed() {
        var item = report(.off, isHeld: true)
        item.hear(.off)
        #expect(item.isHeld)
        item.asked(for: true, now: .on, refusal: nil)
        #expect(!item.isHeld)
        #expect(item.control == .toggle(isOn: true))
        #expect(item.advice == nil)
        // An entry the user added in System Settings, for this copy.
        var other = report(.off, isHeld: true)
        other.hear(.on)
        #expect(!other.isHeld)
        #expect(other.control == .toggle(isOn: true))
        // What the app kept is out of date when macOS answers at once.
        #expect(!report(.on, isHeld: true).isHeld)
    }

    @Test("macOS opened the app at login and says it isn't listed: the entry works, and is another one's")
    func opened() {
        var item = report(.off)
        item.openedAtLogin()
        #expect(item.isHeld)
        #expect(item.control == .fixed(isOn: true))
        #expect(item.advice == .held(opened: true))
        // Opened again by hand, the next launch no longer knows whether the entry is there.
        #expect(report(.off, isHeld: item.isHeld).control == .elsewhere)
    }

    @Test("Opened at login for an entry of its own, the app has its switch, also after the user turns it off")
    func openedForItsOwn() {
        var item = report(.on)
        item.openedAtLogin()
        #expect(!item.isHeld)
        #expect(item.control == .toggle(isOn: true))
        item.asked(for: false, now: .off, refusal: nil)
        #expect(!item.isHeld)
        #expect(item.control == .toggle(isOn: false))
        // Or in System Settings.
        var other = report(.on)
        other.openedAtLogin()
        other.hear(.off)
        #expect(other.control == .toggle(isOn: false))
    }

    @Test("A build of one's own never puts itself into the list, and can take itself out")
    func ownBuild() {
        #expect(report(.off, isRelease: false).control == .fixed(isOn: false))
        #expect(report(.off, isRelease: false).advice == .releaseOnly)
        var item = report(.on, isRelease: false)
        #expect(item.control == .toggle(isOn: true))
        item.asked(for: false, now: .off, refusal: nil)
        #expect(item.control == .fixed(isOn: false))
        #expect(!report(.off, isHeld: true, isRelease: false).canTryAgain)
    }

    @Test("Any other refusal is told in macOS's words, as a sentence, until something changes")
    func refused() {
        let signature = LoginItemAdvice.Refusal(code: 3, words: "The code signature is not valid")
        var item = report(.off)
        item.asked(for: true, now: .off, refusal: signature)
        #expect(item.control == .toggle(isOn: false))
        #expect(item.advice == .refused("The code signature is not valid."))
        item.hear(.off)
        #expect(item.advice == .refused("The code signature is not valid."))
        item.hear(.on)
        #expect(item.advice == nil)
        let whole = LoginItemAdvice.Refusal(code: 9, words: "macOS is busy. ")
        item.asked(for: false, now: .on, refusal: whole)
        #expect(item.control == .toggle(isOn: true))
        #expect(item.advice == .refused("macOS is busy. "))
        var silent = report(.off)
        silent.asked(for: true, now: .off, refusal: nil)
        #expect(silent.advice == .refused(nil))
        silent.asked(for: true, now: .off, refusal: LoginItemAdvice.Refusal(code: 9, words: " "))
        #expect(silent.advice == .refused(nil))
    }
}
