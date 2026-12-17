// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Schedule.swift (envsurance)

/// When snapshots are taken, as chosen in setup. It keeps the choices of every mode, so switching modes and
/// back loses nothing.
public struct Schedule: Codable, Sendable, Hashable {
    /// The three ways to time snapshots.
    public enum Mode: String, Codable, Sendable, Hashable, CaseIterable {
        /// About a minute after a file changes, with a daily check that catches anything missed.
        case whenFilesChange
        /// Every `intervalMinutes`.
        case interval
        /// On `days` at `hour`:`minute`, in the Mac's time zone.
        case setTime
    }

    /// The days a set time runs on.
    public enum Days: String, Codable, Sendable, Hashable, CaseIterable {
        case everyDay
        case weekdays
        case mondays
        case fridays
        case sundays
    }

    /// The intervals setup offers, in minutes: 15 and 30 minutes, then 1, 6, 12 and 24 hours.
    public static let intervals = [15, 30, 60, 360, 720, 1440]

    public var mode: Mode
    public var intervalMinutes: Int
    public var days: Days
    public var hour: Int
    public var minute: Int

    /// The recommended start: when files change, with an hour and 6:00 PM every day ready in the other modes.
    public init(
        mode: Mode = .whenFilesChange,
        intervalMinutes: Int = 60,
        days: Days = .everyDay,
        hour: Int = 18,
        minute: Int = 0
    ) {
        self.mode = mode
        self.intervalMinutes = intervalMinutes
        self.days = days
        self.hour = hour
        self.minute = minute
    }

    /// The schedule with any value outside what setup offers brought back to the nearest one it does.
    public var normalized: Schedule {
        var copy = self
        if !Schedule.intervals.contains(intervalMinutes) {
            let wanted = intervalMinutes
            copy.intervalMinutes = Schedule.intervals.min { abs($0 - wanted) < abs($1 - wanted) } ?? 60
        }
        copy.hour = min(max(hour, 0), 23)
        copy.minute = min(max(minute, 0), 59)
        return copy
    }
}
