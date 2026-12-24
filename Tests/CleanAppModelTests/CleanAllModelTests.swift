@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// The one review (`CleanAllModel`): its picks are what the Overview's total counts, one confirm runs every ticked
/// group through its own screen's path holding the cleanup guard and `cleanup.lock`, unticked items and groups are left
/// alone, Stop leaves the rest alone, and the notification's Clean takes only the always-safe set.
@Suite("One review for everything")
@MainActor
struct CleanAllModelTests {
    @MainActor private struct World {
        let demo: DemoWorld
        let toolchain: FakeToolchain
        let notifier: RecordingNotifier
        let models: ScreenModels
        let derivedData: URL
        var app: AppModel { models.app }
        var cleanAll: CleanAllModel { models.cleanAll }

        func remove() { demo.remove() }

        func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
    }

    /// The Overview's world: the demo world (7 worktrees a removal by hand accepts), two orphaned DerivedData folders
    /// and a live one, the scripted docker (6.2 GB prunable) and xcrun (two unavailable devices), measured once.
    private func makeWorld() async throws -> World {
        let demo = try await DemoWorld.build()
        let toolchain = FakeToolchain()
        let environment = demo.fixture.environment(scanRoots: [demo.folder]).withFakeTools()
        let app = AppModel(environment: environment, git: demo.fixture.git)
        let root = DerivedDataFixture.root(in: demo.fixture.home)
        try DerivedDataFixture.entry(in: root, "Gone-aaa", workspace: goneWorkspace("A"), kibibytes: 40)
        try DerivedDataFixture.entry(in: root, "Gone-bbb", workspace: goneWorkspace("B"), kibibytes: 100)
        try DerivedDataFixture.entry(in: root, "Live-ccc", workspace: "/usr/bin", kibibytes: 500)
        let notifier = RecordingNotifier()
        let models = ScreenModels(app: app, runner: toolchain.runner, processes: ScriptedProcesses().source, notifier: notifier)
        await models.overview.refresh()
        return World(demo: demo, toolchain: toolchain, notifier: notifier, models: models, derivedData: root)
    }

    /// The guardrail: the review opens with exactly what the Overview's total counts, largest group first, every item
    /// ticked but `cobalt-web`, used 5 days ago; nothing a removal by hand refuses (local work) is in it.
    @Test func theReviewOpensWithWhatTheTotalCounts() async throws {
        let world = try await makeWorld()
        defer { world.remove() }
        let summary = world.models.overview.summary
        #expect(summary.totalBytes > 0)

        await world.cleanAll.begin()
        #expect(world.cleanAll.isShowingSheet && !world.cleanAll.isPreparing)
        let review = try #require(world.cleanAll.review)
        #expect(review.groups.map(\.part) == summary.nonZeroParts, "largest first, like the Overview's rows")
        let web = try #require(review.group(.worktrees)?.cleanable.first { $0.title == "cobalt-web" },
                               "\(review.groups.map { ($0.title, $0.items.map { "\($0.title) \($0.leftAlone ?? "")" }) })")
        #expect(review.unticked == ["worktrees/\(web.id)"] && web.notes.first == "Not ticked: you used it 5 days ago.")
        #expect(review.includedBytes == summary.totalBytes - (web.bytes ?? 0), "the number on the button is what is ticked")
        #expect(review.cleanableBytes == summary.totalBytes + summary.upToBytes, "what it lists is the Overview's total")
        #expect(review.includedUpToBytes == summary.bytes(.docker) && review.includedText(in: .docker).hasPrefix("Up to "))
        #expect(review.confirmTitle == "Prune \(DisplayText.bytes(review.includedBytes))")
        for group in review.groups {
            #expect(review.ticks(group.part) == (group.part == .worktrees ? .some : .all), "\(group.title)")
            #expect(group.leftAlone.isEmpty, "\(group.title): \(group.leftAlone.map(\.title))")
            #expect(group.cleanable.compactMap(\.bytes).reduce(0, +) == summary.bytes(group.part), "\(group.title)")
        }
        #expect(review.group(.worktrees)?.cleanable.count == summary.count(.worktrees))
        #expect(review.included(in: .derivedData).map(\.title).sorted() == ["Gone-aaa", "Gone-bbb"])
        #expect(review.group(.worktrees)?.safetyTag == "Branches kept")
        let removable = Set(world.models.worktrees.linkedRows.filter(\.canRemove).map(\.worktree.path))
        #expect(Set(review.included(in: .worktrees).map(\.id)) == removable.subtracting([web.id]), "never one with local work")

        // Unticking a group or one item takes it out of the total; ticking brings it back.
        var edited = review
        edited.setIncluded(false, group: .docker)
        #expect(edited.ticks(.docker) == .none && edited.includedBytes == review.includedBytes && edited.includedUpToBytes == 0)
        let first = try #require(edited.included(in: .worktrees).first)
        edited.setIncluded(false, item: first, in: .worktrees)
        #expect(edited.ticks(.worktrees) == .some)
        #expect(edited.included(in: .worktrees).count == summary.count(.worktrees) - 2)
        edited.setIncluded(true, group: .worktrees)
        #expect(edited.ticks(.worktrees) == .all && edited.includedBytes == summary.totalBytes)

        // Only Docker ticked: the button says what its number is.
        for group in edited.groups { edited.setIncluded(group.part == .docker, group: group.part) }
        #expect(edited.confirmTitle == "Prune up to \(DisplayText.bytes(summary.bytes(.docker)))")

        world.cleanAll.dismiss()
        #expect(!world.cleanAll.isShowingSheet && world.cleanAll.review == nil)
    }

    /// A worktree you may still be using can go (its work is safe) but is never ticked for you: used in the last week, or
    /// Bonsai couldn't tell when, or whether an app works inside it.
    @Test func aWorktreeYouMayStillBeUsingStartsUnticked() throws {
        func item(_ name: String, idle: IdleReport, notes: [SafetyReason] = []) -> RemovalConfirmation.Item {
            let worktree = Worktree(path: "/tmp/\(name)", repoPath: "/tmp/r", head: "abc", branch: name, isMain: false, kind: .sibling)
            return RemovalConfirmation.Item(assessment: WorktreeAssessment(
                worktree: worktree, idle: idle, safety: SafetyReport(blockers: [], notes: notes, autoBlockers: notes),
                estimatedBytes: 1_000
            ))
        }
        let review = CleanAllReview(groups: [.init(.worktrees(RemovalConfirmation(items: [
            item("today", idle: .idle(days: 0), notes: [.recentlyActive(days: 0)]),
            item("sixth-day", idle: .idle(days: 6), notes: [.recentlyActive(days: 6)]),
            item("a-week", idle: .idle(days: 7), notes: [.recentlyActive(days: 7)]),
            item("old", idle: .idle(days: 60)),
            item("no-date", idle: .unknown, notes: [.idleUnknown]),
            item("no-process-list", idle: .idle(days: 60), notes: [.inUseUnknown]),
        ])))])
        #expect(review.included(in: .worktrees).map(\.title) == ["a-week", "old"])
        #expect(review.startedUntickedCount == 4 && review.includedBytes == 2_000 && review.cleanableBytes == 6_000)
        let notes = Dictionary(uniqueKeysWithValues: try #require(review.group(.worktrees)).items.map { ($0.title, $0.notes) })
        #expect(notes["today"] == ["Not ticked: you used it today."])
        #expect(notes["no-date"] == ["Not ticked: Bonsai couldn't tell when you last used it."])
        #expect(notes["no-process-list"] == ["Not ticked: Bonsai couldn't check whether an app works inside it."])
        #expect(notes["a-week"] == [] && notes["old"] == [])
        var picked = review
        picked.setIncluded(true, group: .worktrees)
        #expect(picked.included(in: .worktrees).count == 6, "all of them can go once you tick them")
    }

    /// One confirm runs every ticked group through its screen's path, one after another, holding the guard and
    /// `cleanup.lock` the whole time; an unticked worktree stays; everything lands in the log.
    @Test func oneConfirmRunsEveryTickedGroupHoldingTheLock() async throws {
        let world = try await makeWorld()
        defer { world.remove() }
        await world.cleanAll.begin()
        let review = try #require(world.cleanAll.review)
        let kept = try #require(review.included(in: .worktrees).first)
        world.cleanAll.setIncluded(false, item: kept, in: .worktrees)
        let removed = review.included(in: .worktrees).filter { $0.id != kept.id }

        // The docker prune runs first (the largest group); hold it there to look at the run from outside.
        let gate = CallGate()
        world.toolchain.hold = gate.hold { $0.arguments == ["system", "prune", "-f"] }
        let run = Task { await world.cleanAll.confirm() }
        try await gate.waitUntilReached()
        #expect(world.cleanAll.isRunning && world.app.isCleaningUp)
        #expect(world.cleanAll.progress?.part == .docker)
        #expect(try CleanupLock.tryAcquire(environment: world.app.environment) == nil, "the lock is held by the run")
        #expect(await world.app.cleaningUp { true } == nil, "and the in-app guard: no other cleanup starts")
        gate.release()
        let report = try #require(await run.value)

        #expect(!world.cleanAll.isRunning && world.cleanAll.report != nil)
        #expect(report.busy == nil && !report.stopped)
        #expect(report.groups.map(\.part) == review.groups.map(\.part))
        #expect(report.groups.allSatisfy { !$0.notStarted && $0.problems.isEmpty }, "\(report.groups.map(\.problems))")
        #expect(world.toolchain.pruneCalls.count == 1 && world.toolchain.deleteCalls.count == 1)
        for item in removed {
            #expect(!world.exists(URL(fileURLWithPath: item.id)), "\(item.title) removed")
        }
        #expect(world.exists(URL(fileURLWithPath: kept.id)), "unticked: left alone")
        #expect(try world.exists(world.demo.url("cobalt-web")), "used last week: never ticked, so left alone")
        #expect(!world.exists(world.derivedData.appending(path: "Gone-aaa")))
        #expect(!world.exists(world.derivedData.appending(path: "Gone-bbb")))
        #expect(world.exists(world.derivedData.appending(path: "Live-ccc")))

        let log = try RemovalLog(environment: world.app.environment).entries()
        #expect(log.filter { $0.action == .worktreeRemove }.count == removed.count)
        #expect(log.filter { $0.action == .derivedDataDelete }.count == 2)
        #expect(report.summary.hasPrefix("Pruned everything you picked"), "\(report.summary)")
        #expect(world.models.worktrees.linkedRows.contains { $0.worktree.path == kept.id })
        #expect(!world.models.worktrees.linkedRows.contains { row in removed.contains { $0.id == row.worktree.path } })
        #expect(!world.cleanAll.isUpdatingScreens, "the screens looked again before confirm returned")
        world.cleanAll.dismiss()
        #expect(!world.cleanAll.isShowingSheet)
    }

    /// Another cleanup holding `cleanup.lock` refuses the whole run before anything is touched; an unticked group never
    /// runs.
    @Test func aBusyLockRefusesTheWholeRunAndUntickedGroupsNeverRun() async throws {
        let world = try await makeWorld()
        defer { world.remove() }
        await world.cleanAll.begin()
        let review = try #require(world.cleanAll.review)
        world.cleanAll.setIncluded(false, group: .docker)
        world.cleanAll.setIncluded(false, group: .worktrees)

        let lock = try #require(try CleanupLock.tryAcquire(environment: world.app.environment))
        let refused = try #require(await world.cleanAll.confirm())
        lock.release()
        #expect(refused.busy == CleanupLock.busyMessage)
        #expect(refused.groups.allSatisfy { $0.notStarted } && refused.cleanedCount == 0)
        #expect(refused.summary == "Nothing was pruned. Another Bonsai cleanup is running; nothing was deleted.")
        #expect(world.toolchain.changingCalls.isEmpty)
        #expect(world.exists(world.derivedData.appending(path: "Gone-aaa")))
        #expect(try RemovalLog(environment: world.app.environment).entries().isEmpty)

        await world.cleanAll.begin()
        world.cleanAll.setIncluded(false, group: .docker)
        world.cleanAll.setIncluded(false, group: .worktrees)
        let report = try #require(await world.cleanAll.confirm())
        #expect(report.groups.map(\.part) == review.groups.map(\.part).filter { $0 != .docker && $0 != .worktrees })
        #expect(world.toolchain.pruneCalls.isEmpty, "Docker was unticked")
        #expect(world.toolchain.deleteCalls.count == 1)
        #expect(!world.exists(world.derivedData.appending(path: "Gone-aaa")))
        for item in review.included(in: .worktrees) {
            #expect(world.exists(URL(fileURLWithPath: item.id)), "\(item.title): its group was unticked")
        }
    }

    /// Stop: the item in progress finishes, the groups after it never start.
    @Test func stopLeavesTheRestAlone() async throws {
        let world = try await makeWorld()
        defer { world.remove() }
        await world.cleanAll.begin()
        let review = try #require(world.cleanAll.review)
        let gate = CallGate()
        world.toolchain.hold = gate.hold { $0.arguments == ["system", "prune", "-f"] }
        let run = Task { await world.cleanAll.confirm() }
        try await gate.waitUntilReached()
        world.cleanAll.stop()
        #expect(world.cleanAll.stopRequested)
        gate.release()
        let report = try #require(await run.value)

        #expect(report.stopped)
        #expect(report.groups.first?.part == .docker && report.groups.first?.notStarted == false, "in progress: it finished")
        #expect(report.groups.dropFirst().allSatisfy { $0.notStarted })
        #expect(world.toolchain.deleteCalls.isEmpty)
        for item in review.included(in: .worktrees) {
            #expect(world.exists(URL(fileURLWithPath: item.id)), "\(item.title) never started")
        }
        #expect(world.exists(world.derivedData.appending(path: "Gone-aaa")))
        #expect(report.summary.hasPrefix("Stopped. Pruned part of what you picked"), "\(report.summary)")
        #expect(report.summary.contains("Not started: "), "\(report.summary)")
    }

    /// The notification's Clean: only the always-safe set (here the orphaned DerivedData), never worktrees, Docker or
    /// simulators; then a notification with what went and the free space now.
    @Test func theSafeSetNeverTouchesWorktreesDockerOrSimulators() async throws {
        let world = try await makeWorld()
        defer { world.remove() }
        let worktrees = world.models.worktrees.linkedRows.filter(\.canRemove).map(\.url)
        world.app.disk.read = { _ in DiskSpaceModel.Reading(free: 5_000_000_000, total: 500_000_000_000, name: "Macintosh HD") }

        let report = try #require(await world.cleanAll.cleanSafeSet())
        #expect(report.busy == nil)
        #expect(Set(report.groups.map(\.part)) == [.derivedData], "the other safe parts have nothing in this world")
        #expect(world.toolchain.changingCalls.isEmpty, "no docker prune, no simulators delete")
        #expect(worktrees.allSatisfy { world.exists($0) }, "no worktree is touched")
        #expect(!world.exists(world.derivedData.appending(path: "Gone-aaa")))
        #expect(world.exists(world.derivedData.appending(path: "Live-ccc")))

        let posted = try #require(world.notifier.posted.last)
        #expect(posted.identifier == NotificationContent.safeCleanIdentifier && posted.opens == .recentlyRemoved)
        #expect(posted.body.hasPrefix("Cleaned 2 DerivedData folders"), "\(posted.body)")
        #expect(posted.body.hasSuffix(" free on Macintosh HD now."), "\(posted.body)")

        // Busy: nothing is looked at or deleted, and the notification says so.
        let lock = try #require(try CleanupLock.tryAcquire(environment: world.app.environment))
        defer { lock.release() }
        let refused = try #require(await world.cleanAll.cleanSafeSet())
        #expect(refused.busy != nil && refused.groups.isEmpty)
        #expect(world.notifier.posted.last?.body == "Didn't clean: another Bonsai cleanup is running. Nothing was deleted; "
            + "try again from Bonsai.")
    }

    /// Low on space: the notification offers Clean (the always-safe set's size) and Review (the whole total).
    @Test func theLowSpaceNotificationOffersCleanAndReview() async throws {
        let world = try await makeWorld()
        defer { world.remove() }
        world.app.disk.read = { _ in DiskSpaceModel.Reading(free: 3_000_000_000, total: 500_000_000_000, name: "Macintosh HD") }
        await world.models.menuBar.refresh()
        let summary = world.models.overview.summary
        let posted = try #require(world.notifier.posted.first { $0.identifier == NotificationContent.lowSpaceIdentifier })
        #expect(posted.actions == [
            .init(kind: .cleanSafeSet, title: "Clean \(DisplayText.bytes(summary.bytes(ReclaimSummary.alwaysSafe)))"),
            .init(kind: .review, title: "Review"),
        ])
        #expect(posted.body.hasSuffix("Bonsai can free about \(DisplayText.bytes(summary.totalBytes))."), "\(posted.body)")
    }
}
