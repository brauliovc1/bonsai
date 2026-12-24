@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// One cleanup at a time with auto clean, and when its checks run.
@Suite("Auto clean guard and schedule")
@MainActor
struct AutoModeScheduleTests {
    @Test func aManualCleanupKeepsTheRunFromStartingAndTheNextCheckTriesAgain() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8)
        defer { world.remove() }
        let gate = Gate()
        let manual = Task { await world.app.cleaningUp { await gate.wait() } }
        #expect(await eventually { world.app.isCleaningUp })

        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun == nil, "it did not start")
        #expect(world.autoMode.error == "Auto clean waited: another cleanup is still running. The next check tries again.")
        #expect(try world.derivedDataNames().count == 3)
        #expect(world.app.busyReason == "another cleanup is still running")

        await gate.open()
        _ = await manual.value
        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun?.categories.first?.cleanedCount == 2, "the next check ran it")
        #expect(try world.derivedDataNames() == ["Live-ccc"])
    }

    @Test func manualCleanupsAreRefusedWhileAutoCleanRuns() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 8)
        defer { world.remove() }
        await world.app.refresh()
        let worktrees = world.models.worktrees
        let confirmation = await worktrees.prepareRemoval(worktrees.ids([try world.url("atlas-review")]))
        #expect(confirmation.allowed.count == 1)

        var outcomes: [RemovalOutcome] = []
        var reason = ""
        world.autoMode.beforeCategories = {
            reason = world.app.busySentence
            outcomes = await worktrees.confirmRemoval(confirmation)
        }
        await world.autoMode.runNow()

        #expect(reason == "Auto clean is running.")
        #expect(outcomes.map(\.error) == ["Auto clean is running"])
        #expect(try world.exists("atlas-review"), "the manual removal was refused")
        #expect(try world.removedNames() == ["Gone-aaa", "Gone-bbb"], "the auto run went on")
        #expect(!world.app.isAutoRunning && !world.app.isCleaningUp)
        #expect(world.app.busyReason == "another cleanup is still running")
    }

    @Test func checksRunOncePerDay() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 1)
        defer { world.remove() }
        let start = world.clock.now

        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun?.date == start, "never ran: runs")
        #expect(world.autoMode.nextRun == start.addingTimeInterval(86_400))
        #expect(world.autoMode.nextRunText.hasPrefix("Next run: after "))

        world.clock.set(start.addingTimeInterval(23 * 3_600))
        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun?.date == start, "23 h (an hourly check): no run")
        world.clock.set(start.addingTimeInterval(23 * 3_600 + 59 * 60))
        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun?.date == start, "23 h 59 m: no run")

        world.clock.set(start.addingTimeInterval(86_400))
        await world.autoMode.checkSchedule()
        #expect(try world.saved().lastAutoRun?.date == world.clock.now, "24 h: runs")
        #expect(world.notifier.posted.count == 2, "one notification per run")
        #expect(AutoSchedule.checkInterval == 3_600 && AutoSchedule.checkTolerance == 600, "checked hourly")
    }

    @Test func theLaunchAndWakeChecksRunIt() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: 1)
        defer { world.remove() }
        let center = NotificationCenter()
        let wake = Notification.Name("test.didWake")
        let scheduler = AutoModeScheduler(model: world.autoMode)
        // The wake check's wait is held until the test lets it go, so nothing depends on how fast this runs.
        let delays = Box<[Duration]>([])
        let wait = Box(Gate())
        scheduler.sleep = { delay in
            await MainActor.run { delays.value.append(delay) }
            await wait.value.wait()
        }
        scheduler.start(wakeCenter: center, wakeName: wake, hourly: false)
        defer { scheduler.stop() }

        #expect(await eventually { (try? world.saved().lastAutoRun) != nil }, "the launch check")
        #expect(await eventually { !world.autoMode.isRunning })
        let first = try #require(try world.saved().lastAutoRun?.date)

        center.post(name: wake, object: nil)
        #expect(await eventually { scheduler.wakeChecksBegun == 1 })
        await wait.value.open()
        await scheduler.wakeCheck?.value
        #expect(try world.saved().lastAutoRun?.date == first, "woke within a day: no run")

        world.clock.advance(by: 86_400)
        wait.value = Gate()
        center.post(name: wake, object: nil)
        #expect(await eventually { scheduler.wakeChecksBegun == 2 })
        #expect(await eventually { delays.value.count == 2 }, "the check is waiting")
        #expect(try !world.autoMode.isRunning && world.saved().lastAutoRun?.date == first, "not right at the wake: it waits a while first")
        #expect(delays.value == [AutoSchedule.wakeDelay, AutoSchedule.wakeDelay], "and waits the app's delay")
        await wait.value.open()
        await scheduler.wakeCheck?.value
        #expect(try world.saved().lastAutoRun?.date == world.clock.now, "woke a day later: runs")
        #expect(AutoModeScheduler.identifier == "io.github.brauliovc1.bonsai.auto")
        #expect(AutoSchedule.wakeDelay == .seconds(300))
    }

    @Test func theOverviewRowShowsOffReportOnlyAndOnWithTheRuns() async throws {
        let world = try await AutoWorld.make(enabledDaysAgo: nil)
        defer { world.remove() }
        let overview = world.models.overview
        #expect(overview.autoClean.title == "Auto clean is off")
        #expect(overview.autoClean.detail == "Once a day, it can clean tool caches, old build data and dependency folders of idle projects.")
        #expect(overview.autoClean.buttonTitle == "Turn on…")

        await world.autoMode.enable(.derivedData)
        let end = world.clock.now.addingTimeInterval(7 * 86_400).formatted(.dateTime.day().month(.abbreviated))
        #expect(overview.autoClean.title == "Auto clean is report-only until \(end)")
        #expect(overview.autoClean.detail == "Covers Xcode DerivedData. It lists what it would clean and deletes nothing yet. Last run: never.")
        #expect(overview.autoClean.buttonTitle == "Settings…")

        await world.autoMode.runNow()
        let ran = world.clock.now.formatted(date: .abbreviated, time: .shortened)
        #expect(overview.autoClean.detail.contains("Last run: \(ran), Xcode DerivedData: report only, would clean 2 DerivedData folders"),
                "\(overview.autoClean.detail)")

        world.clock.advance(by: 8 * 86_400)
        #expect(overview.autoClean.title.hasPrefix("Auto clean is on, next run "), "\(overview.autoClean.title)")
        #expect(overview.autoClean.detail.hasPrefix("Covers Xcode DerivedData. Last run: \(ran)"))
        #expect(world.autoMode.reportOnlyText(.derivedData) == nil)
    }

    @Test func theNextRunIsSaidInPlainWords() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 10))!
        func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))! }
        #expect(AutoCleanLine.nextRun(at(9, 21), now: now, calendar: calendar) == "tonight")
        #expect(AutoCleanLine.nextRun(at(9, 14), now: now, calendar: calendar).hasPrefix("today at "))
        #expect(AutoCleanLine.nextRun(at(10, 9), now: now, calendar: calendar) == "tomorrow")
        #expect(AutoCleanLine.nextRun(at(15, 9), now: now, calendar: calendar).hasPrefix("on "))
        #expect(AutoCleanLine.nextRun(at(9, 9), now: now, calendar: calendar) == "at the next check")
        #expect(AutoCleanLine.nextRun(nil, now: now, calendar: calendar) == "at the next check")
    }
}

/// Holds a task until opened.
actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}
