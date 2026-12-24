import CleanCore
import Foundation
import Testing

@Suite("AutoSchedule")
struct AutoScheduleTests {
    private let enabledAt = Date(timeIntervalSince1970: 1_800_000_000)

    private func settings(enabled: Bool = true, lastRun: Date? = nil, reportOnlyDays: Int = 7) -> Settings {
        Settings(
            reportOnlyDays: reportOnlyDays,
            lastAutoRun: lastRun.map { AutoRunSummary(date: $0) },
            autoCleanSince: AutoCleanSwitches(toolCaches: enabled ? enabledAt : nil)
        )
    }

    @Test func runsOncePerDay() {
        let last = enabledAt.addingTimeInterval(3_600)
        let settings = settings(lastRun: last)
        #expect(!AutoSchedule.shouldRun(now: last.addingTimeInterval(23 * 3_600 + 59 * 60), settings: settings), "23 h 59 m")
        #expect(!AutoSchedule.shouldRun(now: last.addingTimeInterval(86_399), settings: settings))
        #expect(AutoSchedule.shouldRun(now: last.addingTimeInterval(86_400), settings: settings), "24 h")
        #expect(AutoSchedule.shouldRun(now: last.addingTimeInterval(3 * 86_400), settings: settings))
    }

    @Test func runsWhenItNeverRanAndNeverWhenOff() {
        #expect(AutoSchedule.shouldRun(now: enabledAt, settings: settings()))
        #expect(!AutoSchedule.shouldRun(now: enabledAt, settings: settings(enabled: false)))
        #expect(!AutoSchedule.shouldRun(now: enabledAt.addingTimeInterval(10 * 86_400),
                                        settings: settings(enabled: false, lastRun: enabledAt)))
    }

    @Test func aLastRunInTheFutureCountsAsOld() {
        let settings = settings(lastRun: enabledAt.addingTimeInterval(30 * 86_400))
        #expect(AutoSchedule.shouldRun(now: enabledAt.addingTimeInterval(86_400), settings: settings))
        #expect(AutoSchedule.nextRun(now: enabledAt, settings: settings) == enabledAt)
    }

    @Test func theReportOnlyWeekEndsExactlyAfterItsDays() throws {
        let settings = settings()
        let end = try #require(settings.reportOnlyEndsAt(.toolCaches))
        #expect(end == enabledAt.addingTimeInterval(7 * 86_400))
        #expect(settings.isReportOnly(.toolCaches, now: enabledAt))
        #expect(settings.isReportOnly(.toolCaches, now: end.addingTimeInterval(-1)), "the last second")
        #expect(!settings.isReportOnly(.toolCaches, now: end), "the first second after")
        #expect(settings.reportOnlyEndsAt(.derivedData) == nil && settings.isReportOnly(.derivedData, now: .distantFuture),
                "off: when in doubt, nothing is deleted")

        let none = self.settings(reportOnlyDays: 0)
        #expect(!none.isReportOnly(.toolCaches, now: enabledAt))
        #expect(none.isReportOnly(.toolCaches, now: enabledAt.addingTimeInterval(-1)))
    }

    @Test func theNextRunIsADayAfterTheLast() {
        let last = enabledAt.addingTimeInterval(3_600)
        let settings = settings(lastRun: last)
        #expect(AutoSchedule.nextRun(now: last.addingTimeInterval(60), settings: settings) == last.addingTimeInterval(86_400))
        let late = last.addingTimeInterval(2 * 86_400)
        #expect(AutoSchedule.nextRun(now: late, settings: settings) == late, "overdue: now")
        #expect(AutoSchedule.nextRun(now: last, settings: self.settings(enabled: false, lastRun: last)) == nil)
    }

    /// The categories share the daily run: one on is enough for it to be due; their switches and run lines round-trip.
    @Test func theCategoriesShareTheDailyRunAndRoundTrip() throws {
        var settings = Settings()
        #expect(!settings.anyAutoEnabled && !AutoSchedule.shouldRun(now: enabledAt, settings: settings))
        #expect(AutoSchedule.nextRun(now: enabledAt, settings: settings) == nil)
        settings.autoCleanSince.toolCaches = enabledAt
        #expect(settings.anyAutoEnabled && settings.isAutoCleanEnabled(.toolCaches) && !settings.isAutoCleanEnabled(.derivedData))
        #expect(settings.autoCleanSince.enabled == [.toolCaches])

        settings.lastAutoRun = AutoRunSummary(date: enabledAt, categories: [
            AutoCleanRun(category: .toolCaches, reportOnly: false, plannedCount: 3, estimatedBytes: 30, cleanedCount: 2,
                         freedBytes: 20, leftAlone: ["npm: in use"]),
        ])
        settings.lowSpaceNotifiedAt = enabledAt
        let data = try CleanJSON.encoder().encode(settings)
        #expect(try CleanJSON.decoder().decode(Settings.self, from: data) == settings)
        #expect(settings.lastAutoRun?.freedBytes == 20)
    }

    /// Files from before 0.1.6, when auto mode could remove worktrees, and from a newer version still read. What they say
    /// about worktrees turns nothing on, and is gone the next time the file is written.
    @Test func oldAndNewerFilesStillRead() throws {
        let old = Data(#"""
            {"autoEnabled":true,"autoEnabledAt":"2026-01-01T00:00:00Z","includeClaudeInAuto":true,"idleThresholdDays":60,
             "lastAutoRun":{"date":"2026-01-01T00:00:00Z","reportOnly":false,"removedCount":2,"freedBytes":5}}
            """#.utf8)
        let decoded = try CleanJSON.decoder().decode(Settings.self, from: old)
        #expect(!decoded.anyAutoEnabled && decoded.idleThresholdDays == 60)
        #expect(decoded.lastAutoRun?.date == Date(timeIntervalSince1970: 1_767_225_600))
        #expect(decoded.lastAutoRun?.categories == [] && decoded.lastAutoRun?.freedBytes == 0)
        #expect(decoded.lowSpaceNotifiedAt == nil)
        let written = String(decoding: try CleanJSON.encoder().encode(decoded), as: UTF8.self)
        #expect(!written.contains("autoEnabled") && !written.contains("includeClaudeInAuto") && !written.contains("removedCount"))

        let newer = Data(#"""
            {"autoCleanSince":{"toolCaches":"2026-01-01T00:00:00Z","gradleDaemons":"2026-01-01T00:00:00Z"},
             "lastAutoRun":{"date":"2026-01-01T00:00:00Z","categories":[{"category":"gradleDaemons","reportOnly":false}]}}
            """#.utf8)
        let fromNewer = try CleanJSON.decoder().decode(Settings.self, from: newer)
        #expect(fromNewer.autoCleanSince.enabled == [.toolCaches], "a category this version doesn't know is ignored")
        #expect(fromNewer.lastAutoRun != nil && fromNewer.lastAutoRun?.categories == [])
    }
}
