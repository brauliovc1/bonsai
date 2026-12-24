@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// Auto clean runs on the demo world and its DerivedData, with a fake clock and a recording notifier.
@Suite("Auto clean runs")
@MainActor
struct AutoModeModelTests {
    /// Worktrees go only by hand: with every category on and past its week, a run removes none, not even one that is
    /// clean, pushed and idle for 45 days.
    @Test func aRunNeverRemovesAWorktree() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8, categories: AutoCleanCategory.allCases)
        defer { world.remove() }
        await world.app.refresh()
        let worktrees = world.models.worktrees.linkedRows.map(\.url).filter { FileManager.default.fileExists(atPath: $0.path) }
        #expect(worktrees.count > 5)
        let archive = try #require(world.models.worktrees.linkedRows.first { $0.url.lastPathComponent == "atlas-archive" })
        #expect(archive.assessment.status == .autoReady, "nothing would stop its removal")

        let summary = try #require(await world.autoMode.runNow())
        #expect(summary.categories.map(\.category) == AutoCleanCategory.allCases)
        #expect(worktrees.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        #expect(try world.logEntries().allSatisfy { !$0.action.isWorktreeRemoval })
        #expect(try world.derivedDataNames() == ["Live-ccc"])
    }

    /// A settings file from before 0.1.6 with auto mode on for worktrees: that switch is gone, so nothing is on.
    @Test func anOldFileWithWorktreeAutoModeOnTurnsNothingOn() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        defer { world.remove() }
        let file = SettingsStore(environment: world.environment).fileURL
        try Data(#"""
            {"autoEnabled": true, "autoEnabledAt": "2026-01-01T00:00:00Z", "includeClaudeInAuto": true, "reportOnlyDays": 0,
             "lastAutoRun": {"date": "2026-02-01T00:00:00Z", "reportOnly": false, "removedCount": 2, "freedBytes": 5}}
            """#.utf8).write(to: file)
        world.app.reloadSettings()

        #expect(!world.autoMode.isAnyEnabled && world.autoMode.statusText == "Auto clean: off")
        await world.autoMode.checkSchedule()
        #expect(await world.autoMode.runNow() == nil)
        #expect(world.app.scanCount == 0)
        #expect(try world.exists("atlas-archive") && world.logEntries().isEmpty)
        #expect(world.notifier.posted.isEmpty && world.notifier.authorizationRequests == 0)
    }

    /// The menu bar checks the free space after every run: a run that ends below the warning is followed by the
    /// low-space notice, with the free space the disk reads.
    @Test func aRunThatEndsLowOnSpaceIsFollowedByTheLowSpaceNotice() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8, freeBytes: 3 * 1024 * 1024 * 1024)
        defer { world.remove() }

        try #require(await world.autoMode.runNow() != nil)
        #expect(await eventually { world.notifier.posted.count == 2 })
        #expect(world.notifier.posted.map(\.identifier) == [
            NotificationContent.autoRunIdentifier, NotificationContent.lowSpaceIdentifier,
        ])
        let notice = try #require(world.notifier.posted.last)
        #expect(notice.body.hasPrefix("Low disk space: 3.0 GB free on Macintosh HD, below your 10 GB warning. "), "\(notice.body)")
        #expect(notice.opens == .overview)
    }

    @Test func turningItOffDuringARunStopsIt() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8)
        defer { world.remove() }
        world.autoMode.beforeCategories = { world.autoMode.disable(.derivedData) }

        let summary = try #require(await world.autoMode.runNow())
        #expect(summary.categories.isEmpty)
        #expect(try world.derivedDataNames() == ["Gone-aaa", "Gone-bbb", "Live-ccc"])
        #expect(try world.logEntries().isEmpty)
        #expect(world.notifier.posted.isEmpty, "it is off when the run ends: no notification")
        #expect(world.autoMode.lastRunText.hasSuffix("nothing cleaned."))
    }

    /// Quit during a run: nothing more is cleaned, quitting waits for the run, and nothing new starts.
    @Test func quittingStopsTheRunAndNothingNewStarts() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8)
        defer { world.remove() }
        let quit = Box(false)
        world.autoMode.beforeCategories = {
            Task { @MainActor in
                await world.app.prepareToQuit()
                quit.value = true
            }
            #expect(await eventually { world.app.isQuitting }, "quitting didn't start within \(TestWait.limit)")
            #expect(!quit.value, "quitting waits for the run")
        }

        let summary = try #require(await world.autoMode.runNow())
        #expect(summary.categories.isEmpty)
        #expect(try world.derivedDataNames().count == 3)
        #expect(await eventually { quit.value })
        #expect(world.notifier.posted.isEmpty)
        #expect(await world.app.cleaningUp { true } == nil)
        #expect(world.app.busyReason == "the app is quitting")
    }

    /// A call while a run is finishing (saving, notifying) does nothing either.
    @Test func aCallWhileARunIsFinishingDoesNothing() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8)
        defer { world.remove() }
        var nested: [AutoRunSummary?] = []
        world.notifier.onPost = {
            world.notifier.onPost = nil
            nested.append(await world.autoMode.runNow())
            await world.autoMode.checkSchedule()
        }
        await world.autoMode.runNow()
        #expect(nested.count == 1 && nested[0] == nil)
        #expect(world.notifier.posted.count == 1)
    }

    @Test func twoOverlappingRunsRunOnce() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8)
        defer { world.remove() }

        async let first = world.autoMode.runNow()
        async let second = world.autoMode.runNow()
        let results = await [first, second]
        #expect(results.compactMap { $0 }.count == 1)
        #expect(try world.removedNames() == ["Gone-aaa", "Gone-bbb"])
        #expect(world.notifier.posted.count == 1)
        #expect(!world.autoMode.isRunning)
    }

    @Test func nothingRunsWhileItIsOff() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        defer { world.remove() }
        #expect(await world.autoMode.runNow() == nil)
        #expect(world.autoMode.error == "Auto clean is off.")
        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun == nil)
        #expect(world.notifier.posted.isEmpty && world.app.scanCount == 0)
        #expect(!world.autoMode.canRunNow)
    }
}
