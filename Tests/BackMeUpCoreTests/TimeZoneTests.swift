import Foundation
import Testing
import BackMeUpCore

/// The Mac's time zone changing while BackMeUp runs, as when travelling.
@MainActor
@Suite("Time zone changes")
struct TimeZoneTests {
    static let newYork = TimeZone(identifier: "America/New_York")!
    static let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

    /// Opened in New York on Fri 2 Jan 2026 at 00:10, with a backup from then to 00:30. That's
    /// Thu 1 Jan 21:30 in Los Angeles.
    func harnessBackedUpJustAfterMidnightInNewYork() async -> SchedulerHarness {
        var calendar = SchedulerHarness.utcCalendar
        calendar.timeZone = Self.newYork
        let opened = ISO8601DateFormatter().date(from: "2026-01-02T05:10:00Z")!
        let harness = SchedulerHarness(startingAt: opened, calendar: calendar)
        harness.system.destinationInfo = .configured(Destination(kind: .network, id: "network-id"))
        await harness.start()
        return harness
    }

    func lastCaptions(_ harness: SchedulerHarness) -> [String] {
        harness.scheduler.backupStrip.slots.suffix(2).map(\.caption)
    }

    @Test func theMenuFollowsTheNewTimeZoneByTheNextTick() async {
        let harness = await harnessBackedUpJustAfterMidnightInNewYork()
        #expect(harness.statusLine == "Last backup: today 00:30")
        #expect(harness.nextBackupLine == "Next backup: tomorrow 00:30")
        #expect(lastCaptions(harness).last == "Fri 2 Jan: backed up 00:30")

        harness.system.calendar.timeZone = Self.losAngeles
        await harness.advance(minutes: 1)

        #expect(harness.statusLine == "Last backup: today 21:30")
        #expect(harness.nextBackupLine == "Next backup: tomorrow 21:30")
        #expect(lastCaptions(harness).last == "Thu 1 Jan: backed up 21:30")
    }

    @Test func daysTurnOverAtTheNewTimeZonesMidnight() async {
        let harness = await harnessBackedUpJustAfterMidnightInNewYork()

        harness.system.calendar.timeZone = Self.losAngeles
        await harness.advance(minutes: 3 * 60) // Fri 2 Jan 00:30 in Los Angeles

        #expect(harness.statusLine == "Last backup: yesterday 21:30")
        #expect(harness.nextBackupLine == "Next backup: today 21:30")
        #expect(lastCaptions(harness) == ["Thu 1 Jan: backed up 21:30", "Fri 2 Jan: nothing yet"])
        #expect(harness.system.startedBackups.count == 1)
    }

    @Test func theMenuFollowsAChangeBackToTheFirstTimeZone() async {
        let harness = await harnessBackedUpJustAfterMidnightInNewYork()
        harness.system.calendar.timeZone = Self.losAngeles
        await harness.advance(minutes: 1)
        #expect(harness.statusLine == "Last backup: today 21:30")

        harness.system.calendar.timeZone = Self.newYork
        await harness.advance(minutes: 1)

        #expect(harness.statusLine == "Last backup: today 00:30")
        #expect(harness.nextBackupLine == "Next backup: tomorrow 00:30")
        #expect(lastCaptions(harness).last == "Fri 2 Jan: backed up 00:30")
    }
}
