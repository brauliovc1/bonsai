import CleanCore
import Foundation

/// The one path every auto-mode run takes.
extension AutoModeModel {
    /// The launch, wake and hourly check: runs when `AutoSchedule.shouldRun` says so (on, and at least 24 h
    /// since the last run), with the settings read now. It is asked again under the cleanup lock, so another
    /// app instance that just ran makes this one skip.
    public func checkSchedule() async {
        guard !isRunning, !app.isQuitting else { return }
        repairMissingStartDate()
        guard let settings = try? SettingsEditor.current(app),
              AutoSchedule.shouldRun(now: now, settings: settings) else { return }
        _ = await run(onlyIfDue: true)
    }

    /// Runs auto mode now, on the same path as the scheduled run (report-only inside the window). Does
    /// nothing while a run is going or when auto mode is off; when another cleanup (here, in another app
    /// instance or in the CLI) holds the lock it doesn't start and the next check tries again. Returns what
    /// was saved as `lastAutoRun`, nil when nothing ran.
    @discardableResult
    public func runNow() async -> AutoRunSummary? {
        await run(onlyIfDue: false)
    }

    private enum RunResult {
        /// The worktree outcome (nil when worktree auto mode is off), the summary, and each category's report.
        case ran(AutoRunner.Outcome?, AutoRunSummary, [CleanAllReport.Group])
        case notDue
        case problem(String)
    }

    private func run(onlyIfDue: Bool) async -> AutoRunSummary? {
        guard !isRunning else { return nil }
        isRunning = true
        defer { isRunning = false }
        stopRequested = false
        repairMissingStartDate()
        do {
            guard try SettingsEditor.current(app).anyAutoEnabled else {
                error = "Auto mode is off."
                return nil
            }
        } catch {
            self.error = "Auto mode didn't run: \(error)"
            return nil
        }
        let finished = await app.cleaningUp(byAutoMode: true) { () -> RunResult in
            let result = await planAndRun(onlyIfDue: onlyIfDue)
            // Saved while the lock is still held, so another instance's due check sees this run.
            if case .ran(_, let summary, _) = result { record(summary) }
            return result
        }
        guard let result = finished else {
            error = "Auto mode waited: \(app.busyReason). The next check tries again."
            return nil
        }
        switch result {
        case .notDue:
            return nil
        case .problem(let problem):
            error = "Auto mode didn't run: \(problem)"
            return nil
        case .ran(let outcome, let summary, let groups):
            await finish(outcome, summary: summary, groups: groups)
            return summary
        }
    }

    private func record(_ summary: AutoRunSummary) {
        do {
            try SettingsEditor.update(app) { $0.lastAutoRun = summary }
            error = nil
        } catch {
            self.error = "The run was not recorded: \(error)"
        }
    }

    /// Refreshes and notifies, after the lock is released.
    private func finish(_ outcome: AutoRunner.Outcome?, summary: AutoRunSummary, groups: [CleanAllReport.Group]) async {
        let removedWorktrees = !(outcome?.removed.isEmpty ?? true)
        let cleanedSomething = groups.contains { $0.cleanedCount > 0 }
        if app.isQuitting || (!removedWorktrees && !cleanedSomething) {
            app.reloadLog()
            app.disk.refresh()
        } else if let parts, !groups.isEmpty {
            await parts.finish(groups, rescanWorktrees: removedWorktrees)
        } else {
            await app.cleanupFinished()
        }
        // Nobody wants to hear about a part after turning it off, nor from an app that is quitting.
        let saved = try? SettingsEditor.current(app)
        var said = summary
        if stopRequested || saved?.autoEnabled != true { said.worktreesIncluded = false }
        said.categories = summary.categories.filter { saved?.isAutoCleanEnabled($0.category) == true }
        if !app.isQuitting, let content = NotificationContent.autoRun(said, appName: appName) {
            await notifier.post(content)
        }
        await onRunFinished?()
    }

    /// Scan, plan, run. Inside the cleanup guard and `cleanup.lock`. `started` is the summary's date.
    private func planAndRun(onlyIfDue: Bool) async -> RunResult {
        let started = now
        // Under the lock: another instance may have run since the check outside it.
        if onlyIfDue {
            guard let saved = try? SettingsEditor.current(app), AutoSchedule.shouldRun(now: now, settings: saved) else {
                return .notDue
            }
        }
        await app.refresh()
        if let problem = app.problem { return .problem(problem) }
        guard let scan = app.scan, let git = app.git else { return .problem("nothing was scanned") }
        // The settings the scan read: its verdicts were made with them.
        let settings = app.settings
        guard settings.anyAutoEnabled else { return .problem("auto mode was turned off") }
        var outcome: AutoRunner.Outcome?
        if settings.autoEnabled {
            let plan = AutoPlanner.plan(app.assessments, settings: settings, now: now)
            await afterPlanning()
            let remover = Remover(git: git, settings: settings, environment: app.environment)
            outcome = await AutoRunner(remover: remover).run(plan, knownWorktrees: scan.worktrees) { [weak self] in
                // nil = go on; a model that is gone stops the run.
                guard let self else { return .turnedOff }
                return await stopReason(planned: settings)
            }
        }
        let (runs, groups) = await runCategories(planned: settings)
        var summary = outcome?.summary(date: started) ?? AutoRunSummary(date: started, reportOnly: false)
        summary.worktreesIncluded = settings.autoEnabled
        summary.categories = runs
        return .ran(outcome, summary, groups)
    }

    /// The always-safe categories that are on, one after another, each from a fresh look: inside its report-only week
    /// it only counts what it would clean; after it, everything ready goes through its screen's path, each item
    /// checked again right before its delete, and `categoryStop` asked before each one.
    private func runCategories(planned: Settings) async -> ([AutoCleanRun], [CleanAllReport.Group]) {
        guard let parts else { return ([], []) }
        var runs: [AutoCleanRun] = []
        var groups: [CleanAllReport.Group] = []
        for category in planned.autoCleanSince.enabled {
            guard !app.isQuitting else { break }
            let reportOnly = planned.isReportOnly(category, now: now)
            // Turned off since the run began, or, for a run that deletes, its rules changed: left out.
            guard (try? SettingsEditor.current(app))?.isAutoCleanEnabled(category) == true else { continue }
            if !reportOnly, categoryStop(category, planned: planned) != nil { continue }
            let look = await parts.lookAtEverything(category)
            let ready = look.cleanable
            var run = AutoCleanRun(
                category: category, reportOnly: reportOnly, plannedCount: ready.count,
                estimatedBytes: ready.compactMap(\.bytes).reduce(0, +)
            )
            guard !reportOnly, let payload = CleanAllReview(groups: [look]).runnable(look.part) else {
                runs.append(run)
                continue
            }
            let result = await parts.run(payload, stop: { [weak self] in
                guard let self else { return RemovalStop.turnedOff.sentence }
                return self.categoryStop(category, planned: planned)?.sentence
            })
            let group = CleanAllReport.Group(part: look.part, result: result)
            run.cleanedCount = group.cleanedItems
            run.freedBytes = group.freedBytes ?? 0
            run.leftAlone = group.leftAloneLines
            run.failures = group.failureLines
            runs.append(run)
            groups.append(group)
        }
        return (runs, groups)
    }

    /// Asked before each item of a category's run: nil to go on. Stops when the app is quitting, the category was
    /// turned off (here or on disk), it is back inside a report-only week (turned off and on again), or, for project
    /// folders, the idle threshold changed. The settings are re-read from disk under `settings.lock`; a file that can't
    /// be read stops it.
    func categoryStop(_ category: AutoCleanCategory, planned: Settings) -> RemovalStop? {
        if app.isQuitting { return .quitting }
        guard let saved = try? SettingsEditor.current(app) else { return .rulesChanged }
        guard saved.isAutoCleanEnabled(category) else { return .turnedOff }
        if saved.isReportOnly(category, now: now) { return .rulesChanged }
        if category == .projectFolders, saved.effectiveIdleThresholdDays != planned.effectiveIdleThresholdDays {
            return .rulesChanged
        }
        return nil
    }

    /// Asked before each removal and inside `Remover` right before git runs: nil to go on. Stops when the
    /// app is quitting, auto mode was turned off (here or on disk), or the saved rules are no longer the ones
    /// the plan used (Claude setting, threshold, report-only window). The settings are re-read from disk
    /// under `settings.lock`; a file that can't be read stops the run.
    func stopReason(planned: Settings) -> RemovalStop? {
        if app.isQuitting { return .quitting }
        if stopRequested { return .turnedOff }
        guard let saved = try? SettingsEditor.current(app) else { return .rulesChanged }
        guard saved.autoEnabled else { return .turnedOff }
        let sameRules = saved.includeClaudeInAuto == planned.includeClaudeInAuto
            && saved.effectiveIdleThresholdDays == planned.effectiveIdleThresholdDays
            && !AutoSchedule.isReportOnly(now: now, settings: saved)
        return sameRules ? nil : .rulesChanged
    }
}
