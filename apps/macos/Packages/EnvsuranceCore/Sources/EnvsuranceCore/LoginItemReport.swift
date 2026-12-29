// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/LoginItemReport.swift (envsurance)

/// What the app knows about opening at login, and what it shows for it.
///
/// macOS keeps the list and ties each entry to the code signature of the copy that made it. Of an entry from another
/// copy, such as a build of the user's own beside a release, it tells this copy nothing: it says the same as for an app
/// that isn't listed, and it refuses every change. So once there is a sign of such an entry, the app no longer shows a
/// switch that says off: only System Settings knows.
public struct LoginItemReport: Sendable, Hashable {
    /// What macOS says of this copy of the app.
    public enum Answer: Sendable, Hashable {
        case on
        case off
        /// The app is in macOS's list, and the user switched it off there or has not allowed it yet.
        case waits
    }

    /// What stands beside "Open Envsurance when I log in".
    public enum Control: Sendable, Hashable {
        /// A switch that works.
        case toggle(isOn: Bool)
        /// A switch that shows how it is, and that this copy can't change.
        case fixed(isOn: Bool)
        /// No switch, since only System Settings shows whether it is on.
        case elsewhere
    }

    /// What macOS said when it was last asked.
    public private(set) var answer: Answer
    /// Whether the entry in macOS's list is another copy's. The app keeps this between launches, until macOS answers
    /// for this copy again.
    public private(set) var isHeld: Bool
    /// Whether macOS opened this copy at login for an entry of another one.
    private var opened = false
    /// Whether this copy is a release, the only kind that puts itself into the list.
    private let isRelease: Bool
    /// What macOS said when it last refused something, until its answer changes.
    private var refused: LoginItemAdvice?

    /// A report that starts from macOS's answer and what the app kept.
    public init(answer: Answer, isHeld: Bool, isRelease: Bool) {
        self.answer = answer
        self.isHeld = isHeld && answer == .off
        self.isRelease = isRelease
    }

    // MARK: What the app learns

    /// Takes what macOS says now.
    public mutating func hear(_ now: Answer) {
        guard now != answer else {
            return
        }
        answer = now
        refused = nil
        // Whichever way it changed, macOS speaks of an entry of this copy again.
        isHeld = false
        opened = false
    }

    /// Takes that macOS opened the app when the user logged in. When it says at the same time that this copy isn't in
    /// its list, the entry it went by is another one's.
    public mutating func openedAtLogin() {
        if answer == .off {
            isHeld = true
            opened = true
        }
    }

    /// Takes how a change went: the user asked for `on`, macOS says `now` since, and `refusal` is its error if it gave
    /// one. Its answer counts, not the error.
    public mutating func asked(for on: Bool, now: Answer, refusal: LoginItemAdvice.Refusal?) {
        hear(now)
        switch (on, now) {
        case (true, .on), (false, .off), (_, .waits):
            refused = nil
        case (true, .off):
            if refusal?.code == LoginItemAdvice.Refusal.notPermitted {
                isHeld = true
                refused = nil
            } else {
                refused = .refused(refusal?.sentence)
            }
        case (false, .on):
            refused = .refused(refusal?.sentence)
        }
    }

    // MARK: What the app shows

    public var control: Control {
        switch answer {
        case .on:
            return .toggle(isOn: true)
        case .waits:
            return .toggle(isOn: false)
        case .off:
            if isHeld {
                return opened ? .fixed(isOn: true) : .elsewhere
            }
            return isRelease ? .toggle(isOn: false) : .fixed(isOn: false)
        }
    }

    public var advice: LoginItemAdvice? {
        switch answer {
        case .on:
            return refused
        case .waits:
            return .allow
        case .off:
            if isHeld {
                return .held(opened: opened)
            }
            return isRelease ? refused : .releaseOnly
        }
    }

    /// Whether asking macOS again can help: the entry of another copy may be gone by now.
    public var canTryAgain: Bool {
        answer == .off && isHeld && isRelease
    }
}
