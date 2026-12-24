import CleanCore
import Foundation
import Observation

/// Auto clean: once a day, the categories the person turned on are cleaned (`AutoCleanCategory`: tool caches, orphaned
/// DerivedData, dependency folders of idle projects). Each is its own opt-in, off at first, and only reports for the
/// first `reportOnlyDays` after it is turned on. Never worktrees, Docker or simulators: those go only by hand.
///
/// The scheduled check, the launch and wake checks and Run now share one path (AutoModeModel+Run): each category gets a
/// fresh look and goes through its screen's path, every item checked again right before its delete and the settings
/// re-read from disk before each one; then `lastAutoRun` and at most one notification. The run holds `AppModel`'s
/// cleanup guard and `cleanup.lock` from its first look to its last delete, so it never overlaps a manual cleanup,
/// another app instance or the CLI. Settings are changed the `SettingsModel` way under `settings.lock`: read the file,
/// change only this model's keys, save, reload.
@MainActor
@Observable
public final class AutoModeModel {
    public let app: AppModel
    let notifier: any Notifier
    let appName: String
    public internal(set) var isRunning = false
    /// Why the last change or run didn't go through; nil when it did.
    public internal(set) var error: String?
    /// After every run that got as far as looking (the menu bar refreshes its free space).
    var onRunFinished: (@MainActor () async -> Void)?
    /// Test seam: runs inside the cleanup guard, before the first category is looked at.
    var beforeCategories: @MainActor () async -> Void = {}
    /// The screens' cleanup paths. `ScreenModels` sets it; without it a run has nothing to clean with.
    var parts: CleanupParts?

    public init(app: AppModel, notifier: any Notifier = SilentNotifier(), appName: String = "Bonsai") {
        self.app = app
        self.notifier = notifier
        self.appName = appName
        app.reloadSettings()
    }

    var settings: Settings { app.settings }
    var now: Date { app.environment.now() }

    /// Read-only here; General edits it.
    public var idleThresholdDays: Int { settings.idleThresholdDays }
    public var lastRun: AutoRunSummary? { settings.lastAutoRun }
    public var nextRun: Date? { AutoSchedule.nextRun(now: now, settings: settings) }
    /// Any category's auto clean is on.
    public var isAnyEnabled: Bool { settings.anyAutoEnabled }
    public var canRunNow: Bool { isAnyEnabled && !isRunning && !app.isCleaningUp && !app.isQuitting }

    public func isEnabled(_ category: AutoCleanCategory) -> Bool { settings.isAutoCleanEnabled(category) }
    /// On and inside its report-only week.
    public func isReportOnly(_ category: AutoCleanCategory) -> Bool {
        isEnabled(category) && settings.isReportOnly(category, now: now)
    }
    public func reportOnlyEndsAt(_ category: AutoCleanCategory) -> Date? { settings.reportOnlyEndsAt(category) }

    /// Something is on and every category that is would only report: Run now deletes nothing.
    public var everythingOnIsReportOnly: Bool {
        isAnyEnabled && settings.autoCleanSince.enabled.allSatisfy(isReportOnly)
    }

    /// Turns auto clean on for one category and starts its report-only week now (off and on again starts it again),
    /// then asks for notification permission: here, never at launch. Already on: nothing changes.
    public func enable(_ category: AutoCleanCategory) async {
        do {
            if try SettingsEditor.current(app).isAutoCleanEnabled(category) {
                app.reloadSettings()
                return
            }
            let start = now
            try SettingsEditor.update(app) { $0.autoCleanSince[category] = start }
            error = nil
        } catch {
            self.error = "Auto clean of \(category.title) was not turned on: \(error)"
            return
        }
        _ = await notifier.requestAuthorization()
    }

    /// Turns one category's auto clean off. A run going on stops before that category's next item.
    public func disable(_ category: AutoCleanCategory) {
        do {
            try SettingsEditor.update(app) { $0.autoCleanSince[category] = nil }
            error = nil
        } catch {
            self.error = "Auto clean of \(category.title) was not turned off: \(error)"
        }
    }
}
