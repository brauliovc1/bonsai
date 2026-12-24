@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// Auto clean's categories: each its own opt-in, off at first, report-only for its first week, run in the one daily run
/// under its guard and lock, through its screen's path; never worktrees, Docker or simulators.
@Suite("Auto clean's categories")
@MainActor
struct AutoCleanCategoryTests {
    private func turnOn(_ category: AutoCleanCategory, daysAgo: Int, in world: AutoWorld) throws {
        let since = world.clock.now.addingTimeInterval(-TimeInterval(daysAgo) * 86_400)
        try SettingsStore(environment: world.environment).update { $0.autoCleanSince[category] = since }
        world.app.reloadSettings()
    }

    @Test func eachCategoryStartsOffAndTurningOneOnStartsItsReportOnlyWeek() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        defer { world.remove() }
        let autoMode = world.autoMode
        try SettingsStore(environment: world.environment).update { $0.idleThresholdDays = 45 }
        world.app.reloadSettings()
        #expect(world.notifier.authorizationRequests == 0, "not at launch")
        #expect(AutoCleanCategory.allCases.allSatisfy { !autoMode.isEnabled($0) })
        #expect(!autoMode.isAnyEnabled && !autoMode.canRunNow)

        await autoMode.enable(.toolCaches)
        #expect(autoMode.isEnabled(.toolCaches) && autoMode.isReportOnly(.toolCaches))
        #expect(try world.saved().autoCleanSince.toolCaches == world.clock.now)
        #expect(try world.saved().idleThresholdDays == 45, "other keys are kept")
        #expect(autoMode.isAnyEnabled && autoMode.canRunNow)
        #expect(world.notifier.authorizationRequests == 1, "notifications are asked for when it is turned on")
        let end = world.clock.now.addingTimeInterval(7 * 86_400)
        #expect(autoMode.reportOnlyText(.toolCaches) == "Report-only until \(AutoModeModel.dateText(end)): lists what it "
            + "would clean and deletes nothing.")
        #expect(autoMode.statusText == "Auto clean: report-only until \(AutoModeModel.dateText(end))")
        #expect(AutoSchedule.shouldRun(now: world.clock.now, settings: try world.saved()), "the daily run has work")

        let line = world.models.overview.autoClean
        #expect(line.isOn && line.title == "Auto clean is report-only until \(AutoCleanLine.day(end))")
        #expect(line.detail == "Covers tool caches. It lists what it would clean and deletes nothing yet. Last run: never.")

        world.clock.advance(by: 8 * 86_400)
        await autoMode.enable(.toolCaches)
        #expect(!autoMode.isReportOnly(.toolCaches) && autoMode.statusText == "Auto clean: on", "already on: no new week")
        #expect(world.notifier.authorizationRequests == 1)
        autoMode.disable(.toolCaches)
        #expect(!autoMode.isEnabled(.toolCaches) && !autoMode.isAnyEnabled)
        #expect(try world.saved().autoCleanSince == AutoCleanSwitches())
        await autoMode.enable(.toolCaches)
        #expect(autoMode.isReportOnly(.toolCaches), "off and on again starts the week again")
    }

    /// Inside its first week the category only counts what it would clean.
    @Test func theFirstWeekOnlyReports() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        defer { world.remove() }
        try turnOn(.derivedData, daysAgo: 1, in: world)

        await world.autoMode.checkSchedule()
        let run = try #require(try world.saved().lastAutoRun)
        let derived = try #require(run.categories.first)
        #expect(run.categories.count == 1 && derived.category == .derivedData)
        #expect(derived.reportOnly && derived.plannedCount == 2 && derived.cleanedCount == 0 && derived.estimatedBytes > 0)
        #expect(try world.derivedDataNames() == ["Gone-aaa", "Gone-bbb", "Live-ccc"])
        #expect(try world.logEntries().isEmpty, "nothing was deleted")
        let posted = try #require(world.notifier.posted.last)
        #expect(posted.body.hasPrefix("Auto clean (report only): would clean 2 DerivedData folders (about "), "\(posted.body)")
        #expect(posted.body.hasSuffix("Nothing was deleted.") && posted.opens == .overview)
        #expect(world.autoMode.lastRunText.contains("Xcode DerivedData: report only, would clean 2 DerivedData folders"))

        // Not due again within the day.
        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun?.date == run.date)
    }

    /// After its week, the category cleans everything ready through its screen's path; Docker and simulators are never
    /// touched (nor worktrees: `aRunNeverRemovesAWorktree`).
    @Test func afterItsWeekTheCategoryCleansAndNothingElseIsTouched() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        defer { world.remove() }
        try turnOn(.derivedData, daysAgo: 8, in: world)

        let summary = try #require(await world.autoMode.runNow())
        let derived = try #require(summary.categories.first)
        #expect(!derived.reportOnly && derived.plannedCount == 2 && derived.cleanedCount == 2, "\(derived)")
        #expect(derived.leftAlone.isEmpty && derived.failures.isEmpty)
        #expect(try world.derivedDataNames() == ["Live-ccc"])
        let log = try world.logEntries()
        #expect(log.map(\.action) == [.derivedDataDelete, .derivedDataDelete])
        #expect(world.toolchain.changingCalls.isEmpty, "Docker and simulators are never touched")
        let posted = try #require(world.notifier.posted.last)
        #expect(posted.body.hasPrefix("Auto clean cleaned 2 DerivedData folders, freed "), "\(posted.body)")
        #expect(posted.opens == .recentlyRemoved)
        #expect(world.models.derivedData.orphanRows.isEmpty, "the screen looked again")
    }

    /// Asked before each item: turned off, back in its trial week, or (project folders) a new idle threshold stops it.
    @Test func aCategoryStopsWhenItsRulesChange() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        defer { world.remove() }
        try turnOn(.projectFolders, daysAgo: 8, in: world)
        let planned = try world.saved()
        #expect(world.autoMode.categoryStop(.projectFolders, planned: planned) == nil)

        try SettingsStore(environment: world.environment).update { $0.idleThresholdDays = 45 }
        #expect(world.autoMode.categoryStop(.projectFolders, planned: planned) == .rulesChanged)
        #expect(world.autoMode.categoryStop(.derivedData, planned: planned) == .turnedOff, "never turned on")
        try SettingsStore(environment: world.environment).update { $0.autoCleanSince.projectFolders = world.clock.now }
        #expect(world.autoMode.categoryStop(.projectFolders, planned: planned) == .rulesChanged, "back in its trial week")
        try SettingsStore(environment: world.environment).update { $0.autoCleanSince.projectFolders = nil }
        #expect(world.autoMode.categoryStop(.projectFolders, planned: planned) == .turnedOff)
    }
}
