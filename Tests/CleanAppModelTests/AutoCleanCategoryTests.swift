@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// Auto clean of the always-safe categories: each its own opt-in, off at first, report-only for its first week, run in
/// auto mode's one daily run under its guard and lock, through its screen's path; never worktrees, Docker or
/// simulators unless worktree auto mode itself is on.
@Suite("Auto clean of the always-safe categories")
@MainActor
struct AutoCleanCategoryTests {
    /// The auto world (worktree auto mode off) with two orphaned DerivedData folders and a live one in its home.
    private func makeWorld() async throws -> (AutoWorld, URL) {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        let root = DerivedDataFixture.root(in: world.demo.fixture.home)
        try DerivedDataFixture.entry(in: root, "Gone-aaa", workspace: goneWorkspace("A"), kibibytes: 40)
        try DerivedDataFixture.entry(in: root, "Gone-bbb", workspace: goneWorkspace("B"), kibibytes: 100)
        try DerivedDataFixture.entry(in: root, "Live-ccc", workspace: "/usr/bin", kibibytes: 500)
        return (world, root)
    }

    private func turnOn(_ category: AutoCleanCategory, daysAgo: Int, in world: AutoWorld) throws {
        let since = world.clock.now.addingTimeInterval(-TimeInterval(daysAgo) * 86_400)
        try SettingsStore(environment: world.environment).update { $0.autoCleanSince[category] = since }
        world.app.reloadSettings()
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func eachCategoryStartsOffAndTurningOneOnStartsItsReportOnlyWeek() async throws {
        let (world, _) = try await makeWorld()
        defer { world.remove() }
        let autoMode = world.autoMode
        #expect(AutoCleanCategory.allCases.allSatisfy { !autoMode.isEnabled($0) })
        #expect(!autoMode.isAnyEnabled && !autoMode.canRunNow)

        await autoMode.enable(.toolCaches)
        #expect(autoMode.isEnabled(.toolCaches) && autoMode.isReportOnly(.toolCaches))
        #expect(try world.saved().autoCleanSince.toolCaches == world.clock.now)
        #expect(!autoMode.isEnabled && autoMode.isAnyEnabled && autoMode.canRunNow, "worktree auto mode stays off")
        #expect(world.notifier.authorizationRequests == 1, "notifications are asked for when it is turned on")
        let end = world.clock.now.addingTimeInterval(7 * 86_400)
        #expect(autoMode.reportOnlyText(.toolCaches) == "Report-only until \(AutoModeModel.dateText(end)): lists what it "
            + "would clean and deletes nothing.")
        #expect(autoMode.statusText == "Auto mode: report-only until \(AutoModeModel.dateText(end))")
        #expect(AutoSchedule.shouldRun(now: world.clock.now, settings: try world.saved()), "the daily run has work")

        let line = world.models.overview.autoClean
        #expect(line.isOn && line.title == "Auto clean is report-only until \(AutoCleanLine.day(end))")
        #expect(line.detail == "Covers tool caches. It lists what it would clean and deletes nothing yet. Last run: never.")

        world.clock.advance(by: 8 * 86_400)
        #expect(!autoMode.isReportOnly(.toolCaches) && autoMode.statusText == "Auto mode: on")
        autoMode.disable(.toolCaches)
        #expect(!autoMode.isEnabled(.toolCaches) && !autoMode.isAnyEnabled)
        #expect(try world.saved().autoCleanSince == AutoCleanSwitches())
    }

    /// Inside its first week the category only counts what it would clean; worktree auto mode being off, no worktree
    /// is looked at for removal.
    @Test func theFirstWeekOnlyReports() async throws {
        let (world, root) = try await makeWorld()
        defer { world.remove() }
        try turnOn(.derivedData, daysAgo: 1, in: world)

        await world.autoMode.checkSchedule()
        let run = try #require(try world.saved().lastAutoRun)
        #expect(!run.worktreesIncluded && run.removedCount == 0 && run.plannedCount == 0)
        let derived = try #require(run.categories.first)
        #expect(run.categories.count == 1 && derived.category == .derivedData)
        #expect(derived.reportOnly && derived.plannedCount == 2 && derived.cleanedCount == 0 && derived.estimatedBytes > 0)
        #expect(exists(root.appending(path: "Gone-aaa")) && exists(root.appending(path: "Gone-bbb")))
        #expect(try world.logEntries().isEmpty, "nothing was deleted or removed")
        let posted = try #require(world.notifier.posted.last)
        #expect(posted.body.hasPrefix("Auto clean (report only): would clean 2 DerivedData folders (about "), "\(posted.body)")
        #expect(posted.body.hasSuffix("Nothing was deleted.") && posted.opens == .overview)
        #expect(world.autoMode.lastRunText.contains("Xcode DerivedData: report only, would clean 2 DerivedData folders"))

        // Not due again within the day.
        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun?.date == run.date)
    }

    /// After its week, the category cleans everything ready through its screen's path; worktrees (auto mode off),
    /// Docker and simulators are never touched.
    @Test func afterItsWeekTheCategoryCleansAndNothingElseIsTouched() async throws {
        let (world, root) = try await makeWorld()
        defer { world.remove() }
        try turnOn(.derivedData, daysAgo: 8, in: world)
        let worktrees = world.models.worktrees
        await world.app.refresh()
        let before = worktrees.linkedRows.map(\.url).filter(exists)
        #expect(!before.isEmpty)

        let summary = try #require(await world.autoMode.runNow())
        let derived = try #require(summary.categories.first)
        #expect(!derived.reportOnly && derived.plannedCount == 2 && derived.cleanedCount == 2, "\(derived)")
        #expect(derived.leftAlone.isEmpty && derived.failures.isEmpty)
        #expect(!exists(root.appending(path: "Gone-aaa")) && !exists(root.appending(path: "Gone-bbb")))
        #expect(exists(root.appending(path: "Live-ccc")))
        let log = try world.logEntries()
        #expect(log.map(\.action) == [.derivedDataDelete, .derivedDataDelete])
        #expect(before.allSatisfy { exists($0) }, "worktree auto mode is off: no worktree removed")
        let posted = try #require(world.notifier.posted.last)
        #expect(posted.body.hasPrefix("Auto clean cleaned 2 DerivedData folders, freed "), "\(posted.body)")
        #expect(posted.opens == .recentlyRemoved)
        #expect(world.models.derivedData.orphanRows.isEmpty, "the screen looked again")
    }

    /// With worktree auto mode on too, one run does both: the worktrees first, then the category.
    @Test func worktreesAndCategoriesShareOneRun() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8)
        defer { world.remove() }
        let root = DerivedDataFixture.root(in: world.demo.fixture.home)
        try DerivedDataFixture.entry(in: root, "Gone-aaa", workspace: goneWorkspace("A"), kibibytes: 40)
        try turnOn(.derivedData, daysAgo: 8, in: world)

        let summary = try #require(await world.autoMode.runNow())
        #expect(summary.worktreesIncluded && summary.removedCount > 0, "\(summary)")
        #expect(summary.categories.map(\.category) == [.derivedData] && summary.categories.first?.cleanedCount == 1)
        let actions = try world.logEntries().map(\.action)
        #expect(actions.last == .derivedDataDelete && actions.dropLast().allSatisfy { $0 == .worktreeRemove })
        #expect(summary.totalFreedBytes == summary.freedBytes + (summary.categories.first?.freedBytes ?? 0))
    }

    /// Asked before each item: turned off, back in its trial week, or (project folders) a new idle threshold stops it.
    @Test func aCategoryStopsWhenItsRulesChange() async throws {
        let (world, _) = try await makeWorld()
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
