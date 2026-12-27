// apps/macos/Packages/EnvsuranceCore/Tests/EnvsuranceCoreTests/ScheduleTimingTests.swift (envsurance)
import Foundation
import Testing

@testable import EnvsuranceCore

/// When a check is due, in each way of timing snapshots, with runs missed during sleep caught afterwards. The
/// dates are in Madrid's time zone; Friday 15 January 2027 at 9:00 is the moment most tests look from.
@Suite("Timing")
struct ScheduleTimingTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .gmt
        return calendar
    }()

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        let parts = DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute)
        return try #require(calendar.date(from: parts))
    }

    @Test("As files change: a minute of quiet after a change, and once a day without one")
    func whenFilesChange() throws {
        let schedule = Schedule(mode: .whenFilesChange)
        let now = try at(15, 9)
        let checked = now.addingTimeInterval(-3_600)
        let recent = now.addingTimeInterval(-30)
        let settled = now.addingTimeInterval(-61)
        let beforeCheck = checked.addingTimeInterval(-60)
        let longAgo = now.addingTimeInterval(-Schedule.dailyCheck - 1)
        #expect(!schedule.isDue(now: now, lastCheck: checked, lastChange: nil, opened: nil, calendar: calendar))
        #expect(!schedule.isDue(now: now, lastCheck: checked, lastChange: recent, opened: nil, calendar: calendar))
        #expect(schedule.isDue(now: now, lastCheck: checked, lastChange: settled, opened: nil, calendar: calendar))
        #expect(!schedule.isDue(now: now, lastCheck: checked, lastChange: beforeCheck, opened: nil, calendar: calendar))
        #expect(schedule.isDue(now: now, lastCheck: longAgo, lastChange: nil, opened: nil, calendar: calendar))
        #expect(schedule.isDue(now: now, lastCheck: nil, lastChange: nil, opened: nil, calendar: calendar))
    }

    @Test("As files change: opening the app counts as a change, since nothing saw what happened while it was closed")
    func openedAfterBeingClosed() throws {
        let schedule = Schedule(mode: .whenFilesChange)
        let now = try at(15, 9)
        let checked = now.addingTimeInterval(-3_600)
        let justOpened = now.addingTimeInterval(-30)
        let opened = now.addingTimeInterval(-61)
        let openedBeforeCheck = checked.addingTimeInterval(-60)
        let changing = now.addingTimeInterval(-10)
        #expect(!schedule.isDue(
            now: now, lastCheck: checked, lastChange: nil, opened: justOpened, calendar: calendar))
        #expect(schedule.isDue(now: now, lastCheck: checked, lastChange: nil, opened: opened, calendar: calendar))
        #expect(!schedule.isDue(
            now: now, lastCheck: checked, lastChange: nil, opened: openedBeforeCheck, calendar: calendar))
        // A file that is changing right now gets its quiet minute here too.
        #expect(!schedule.isDue(
            now: now, lastCheck: checked, lastChange: changing, opened: opened, calendar: calendar))
    }

    @Test("On a schedule or at a set time, opening the app changes nothing: the check comes when it was asked for")
    func openedInTheOtherModes() throws {
        let now = try at(15, 9)
        let checked = now.addingTimeInterval(-600)
        let opened = now.addingTimeInterval(-61)
        let hourly = Schedule(mode: .interval, intervalMinutes: 60)
        let evening = Schedule(mode: .setTime, days: .everyDay, hour: 18, minute: 0)
        #expect(!hourly.isDue(now: now, lastCheck: checked, lastChange: nil, opened: opened, calendar: calendar))
        #expect(!evening.isDue(now: now, lastCheck: checked, lastChange: nil, opened: opened, calendar: calendar))
    }

    @Test("On an interval: due once it has passed, however long the Mac slept")
    func interval() throws {
        let schedule = Schedule(mode: .interval, intervalMinutes: 60)
        let now = try at(15, 9)
        let almost = now.addingTimeInterval(-59 * 60)
        let hourAgo = now.addingTimeInterval(-60 * 60)
        let daysAgo = try at(12, 9)
        #expect(!schedule.isDue(now: now, lastCheck: almost, lastChange: nil, opened: nil, calendar: calendar))
        #expect(schedule.isDue(now: now, lastCheck: hourAgo, lastChange: nil, opened: nil, calendar: calendar))
        #expect(schedule.isDue(now: now, lastCheck: daysAgo, lastChange: nil, opened: nil, calendar: calendar))
        #expect(schedule.isDue(now: now, lastCheck: nil, lastChange: nil, opened: nil, calendar: calendar))
    }

    @Test("At a set time: the last time it came round, on its days, decides")
    func setTime() throws {
        let evening = Schedule(mode: .setTime, days: .everyDay, hour: 18, minute: 0)
        let friday = try at(15, 9)
        let thursdayEvening = try at(14, 18)
        let beforeIt = try at(14, 17)
        let afterIt = try at(14, 18, 30)
        #expect(evening.latestTime(atOrBefore: friday, calendar: calendar) == thursdayEvening)
        #expect(evening.isDue(now: friday, lastCheck: beforeIt, lastChange: nil, opened: nil, calendar: calendar))
        #expect(!evening.isDue(now: friday, lastCheck: afterIt, lastChange: nil, opened: nil, calendar: calendar))

        let weekdays = Schedule(mode: .setTime, days: .weekdays, hour: 18, minute: 0)
        let sunday = try at(17, 10)
        let fridayEvening = try at(15, 18)
        #expect(weekdays.latestTime(atOrBefore: sunday, calendar: calendar) == fridayEvening)

        let mondays = Schedule(mode: .setTime, days: .mondays, hour: 9, minute: 0)
        let mondayMorning = try at(18, 9)
        let lastMonday = try at(11, 9, 5)
        #expect(mondays.latestTime(atOrBefore: mondayMorning, calendar: calendar) == mondayMorning)
        #expect(mondays.isDue(
            now: mondayMorning, lastCheck: lastMonday, lastChange: nil, opened: nil, calendar: calendar))
        #expect(!mondays.isDue(
            now: mondayMorning, lastCheck: mondayMorning, lastChange: nil, opened: nil, calendar: calendar))
    }
}
