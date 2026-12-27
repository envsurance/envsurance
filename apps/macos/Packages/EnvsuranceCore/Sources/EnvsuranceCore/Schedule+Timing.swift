// apps/macos/Packages/EnvsuranceCore/Sources/EnvsuranceCore/Schedule+Timing.swift (envsurance)
import Foundation

/// When a check is due, for each way of timing snapshots. A check scans and backs up only what changed, so a
/// check too many costs a scan and writes nothing. A run missed while the Mac slept or the app was closed is
/// caught at the first look after it, and so is a change made while the app was closed.
extension Schedule {
    /// How long files stay unchanged before a change starts a check, when backing up as files change.
    public static let quietPeriod: TimeInterval = 60
    /// How long backing up as files change goes without a check at most, to catch a change it missed.
    public static let dailyCheck: TimeInterval = 86_400

    /// Whether a check is due at `now`, given when the last one started, when files last changed, and when the app
    /// was opened. Nothing sees a change while the app is closed, so when backing up as files change, opening the app
    /// counts as one.
    public func isDue(
        now: Date,
        lastCheck: Date?,
        lastChange: Date?,
        opened: Date?,
        calendar: Calendar = .current
    ) -> Bool {
        switch mode {
        case .whenFilesChange:
            guard let lastCheck else {
                return true
            }
            let latest = max(lastChange ?? .distantPast, opened ?? .distantPast)
            if latest > lastCheck, now.timeIntervalSince(latest) >= Schedule.quietPeriod {
                return true
            }
            return now.timeIntervalSince(lastCheck) >= Schedule.dailyCheck
        case .interval:
            guard let lastCheck else {
                return true
            }
            return now.timeIntervalSince(lastCheck) >= TimeInterval(normalized.intervalMinutes * 60)
        case .setTime:
            guard let latest = latestTime(atOrBefore: now, calendar: calendar) else {
                return false
            }
            guard let lastCheck else {
                return true
            }
            return lastCheck < latest
        }
    }

    /// The last time the set time came round at or before `now`, on one of its days, within the past week.
    public func latestTime(atOrBefore now: Date, calendar: Calendar = .current) -> Date? {
        let settled = normalized
        for daysBack in 0...7 {
            guard
                let day = calendar.date(byAdding: .day, value: -daysBack, to: now),
                let time = calendar.date(bySettingHour: settled.hour, minute: settled.minute, second: 0, of: day)
            else {
                continue
            }
            if time <= now, settled.weekdays.contains(calendar.component(.weekday, from: time)) {
                return time
            }
        }
        return nil
    }

    /// The days a set time runs on, as the calendar numbers them: 1 is Sunday, 7 is Saturday.
    var weekdays: Set<Int> {
        switch days {
        case .everyDay:
            return [1, 2, 3, 4, 5, 6, 7]
        case .weekdays:
            return [2, 3, 4, 5, 6]
        case .mondays:
            return [2]
        case .fridays:
            return [6]
        case .sundays:
            return [1]
        }
    }
}
