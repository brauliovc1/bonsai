import CleanCore
import Foundation
import Observation

/// One review for everything Bonsai can free (the Overview's "Review and clean", the menu window's "Prune…", the
/// low-space notification's "Review"), and the notification's Clean of the always-safe set.
///
/// The sheet opens on a fresh look at every item the Overview's total counts (`CleanAllReview`), ticked except worktrees
/// you may still be using. One confirm
/// runs every ticked group through its own screen's path (`CleanupParts`), one after another, holding the app's cleanup
/// guard and `cleanup.lock` for the whole run, so auto clean, the CLI and a second instance can't overlap it. The run can
/// be stopped between items; the result lists each group's own report, the space freed and the disk before and after.
/// Never "Remove anyway": worktrees with local work aren't among what the total counts.
@MainActor
@Observable
public final class CleanAllModel {
    public let app: AppModel
    let parts: CleanupParts
    let notifier: any Notifier
    let appName: String
    /// The one total as the Overview has it: which parts have something to free. `ScreenModels` sets it.
    @ObservationIgnored var summary: @MainActor () -> ReclaimSummary = { ReclaimSummary([:]) }

    public var isShowingSheet = false
    public internal(set) var isPreparing = false
    public internal(set) var review: CleanAllReview?
    public internal(set) var isRunning = false
    /// The group running now, and how many of its ticked items have had their turn.
    public internal(set) var progress: Progress?
    /// The groups done so far in the running run (the sheet ticks them off).
    public internal(set) var finishedGroups: [ReclaimSummary.Part: CleanAllReport.Group] = [:]
    public internal(set) var report: CleanAllReport?
    /// After the result shows, while the screens look again.
    public internal(set) var isUpdatingScreens = false
    /// Stop was asked for: the item in progress finishes, nothing after it starts.
    public internal(set) var stopRequested = false
    /// The notification's Clean is running (in the background, no sheet).
    public internal(set) var isCleaningSafeSet = false
    @ObservationIgnored var token = 0
    /// Test seam: runs inside the guard, before the first group.
    @ObservationIgnored var beforeRun: @MainActor () async -> Void = {}

    public struct Progress: Equatable, Sendable {
        public var part: ReclaimSummary.Part
        public var done: Int
        public var total: Int
    }

    init(parts: CleanupParts, notifier: any Notifier, appName: String) {
        app = parts.app
        self.parts = parts
        self.notifier = notifier
        self.appName = appName
    }

    /// The menu window or a notification asked for the review. The main window starts it once it is on screen
    /// (`startRequestedReview`), so the sheet always has a window to open on, also when the window was closed.
    public internal(set) var isReviewRequested = false

    public func requestReview() {
        isReviewRequested = true
    }

    /// Called by the main window when it appears and whenever a review is requested: starts the requested one.
    public func startRequestedReview() async {
        guard isReviewRequested else { return }
        isReviewRequested = false
        await begin()
    }

    // MARK: - The sheet

    /// Opens the sheet and fills it once the fresh look is done. While a run goes on it only shows the sheet again.
    public func begin() async {
        isShowingSheet = true
        guard !isRunning else { return }
        token += 1
        let token = token
        review = nil
        report = nil
        finishedGroups = [:]
        progress = nil
        isPreparing = true
        let prepared = await look()
        // Closed (or opened again) while looking: drop this result.
        guard token == self.token, isShowingSheet else { return }
        review = prepared
        isPreparing = false
    }

    /// Every part the total counts with something in it, largest first, looked at again together.
    func look() async -> CleanAllReview {
        let parts = parts
        // Each look waits on git, du, lsof or a tool; they wait together.
        let looks = summary().nonZeroParts.map { part in Task { await parts.lookAtCounted(part) } }
        var groups: [CleanAllReview.Group] = []
        for look in looks { groups.append(await look.value) }
        return CleanAllReview(groups: groups.filter { !$0.items.isEmpty })
    }

    /// Closes the sheet; not while the run goes on.
    public func dismiss() {
        guard !isRunning else { return }
        token += 1
        isShowingSheet = false
        isPreparing = false
        review = nil
        report = nil
        finishedGroups = [:]
        progress = nil
    }

    public func setIncluded(_ included: Bool, item: CleanAllReview.Item, in part: ReclaimSummary.Part) {
        guard !isRunning else { return }
        review?.setIncluded(included, item: item, in: part)
    }

    public func setIncluded(_ included: Bool, group part: ReclaimSummary.Part) {
        guard !isRunning else { return }
        review?.setIncluded(included, group: part)
    }

    /// The person's Stop: the item in progress finishes, nothing after it starts.
    public func stop() {
        guard isRunning else { return }
        stopRequested = true
    }

    /// Runs every ticked group, one after another, holding the cleanup guard and `cleanup.lock` for the whole run;
    /// refused as a whole, deleting nothing, while another cleanup holds either. Then the screens look again.
    @discardableResult
    public func confirm() async -> CleanAllReport? {
        guard let review, !isRunning else { return nil }
        let order = review.groupsToRun.map(\.part)
        guard !order.isEmpty else { return nil }
        isRunning = true
        stopRequested = false
        finishedGroups = [:]
        app.disk.refresh()
        let before = app.disk.freeBytes
        let ran = await app.cleaningUp { () -> [CleanAllReport.Group] in
            await beforeRun()
            return await run(order, review: review)
        }
        app.disk.refresh()
        let groups = ran ?? order.map { CleanAllReport.Group(part: $0, result: .notStarted(app.busyReason)) }
        let report = CleanAllReport(
            groups: groups, freeBefore: before, freeAfter: app.disk.freeBytes, volumeName: app.disk.volumeName,
            busy: ran == nil ? app.busyReason : nil, stopped: stopRequested
        )
        self.report = report
        progress = nil
        isRunning = false
        if ran != nil {
            isUpdatingScreens = true
            await parts.finish(groups, rescanWorktrees: false)
            isUpdatingScreens = false
        }
        return report
    }

    /// Inside the guard: each group in turn, until the person stops or the app quits.
    private func run(_ order: [ReclaimSummary.Part], review: CleanAllReview) async -> [CleanAllReport.Group] {
        var groups: [CleanAllReport.Group] = []
        for part in order {
            guard let payload = review.runnable(part) else { continue }
            let result: CleanAllReport.Result
            if let why = stopReason {
                result = .notStarted(why)
            } else {
                progress = Progress(part: part, done: 0, total: review.included(in: part).count)
                result = await parts.run(payload, stop: { [weak self] in self?.stopReason }, onEach: { [weak self] in
                    self?.progress?.done += 1
                })
            }
            let group = CleanAllReport.Group(part: part, result: result)
            groups.append(group)
            finishedGroups[part] = group
        }
        return groups
    }

    /// Why the next item must not start: the person stopped the run, or the app is quitting.
    var stopReason: String? {
        if app.isQuitting { return "the app is quitting" }
        return stopRequested ? "you stopped the cleanup before its turn" : nil
    }

    // MARK: - The always-safe set (the notification's Clean)

    /// The low-space notification's Clean: everything the always-safe categories hold now (tool caches, orphaned
    /// DerivedData, dependency folders of idle projects; never worktrees, Docker or simulators), from a fresh look, in
    /// the background, holding the cleanup guard and `cleanup.lock`. Then a notification says what it freed.
    @discardableResult
    public func cleanSafeSet() async -> CleanAllReport? {
        guard !isCleaningSafeSet else { return nil }
        isCleaningSafeSet = true
        defer { isCleaningSafeSet = false }
        app.disk.refresh()
        let before = app.disk.freeBytes
        if app.scan == nil { await app.refresh() }
        let ran = await app.cleaningUp { () -> [CleanAllReport.Group] in
            var groups: [CleanAllReport.Group] = []
            for category in AutoCleanCategory.allCases {
                let look = await parts.lookAtEverything(category)
                guard let payload = CleanAllReview(groups: [look]).runnable(look.part) else { continue }
                let result = await parts.run(payload, stop: { [weak self] in self?.app.isQuitting == true ? "the app is quitting" : nil })
                groups.append(CleanAllReport.Group(part: look.part, result: result))
            }
            return groups
        }
        app.disk.refresh()
        let report = CleanAllReport(
            groups: ran ?? [], freeBefore: before, freeAfter: app.disk.freeBytes, volumeName: app.disk.volumeName,
            busy: ran == nil ? app.busyReason : nil, stopped: false
        )
        if let ran { await parts.finish(ran, rescanWorktrees: false) }
        if !app.isQuitting { await notifier.post(.safeClean(report, appName: appName)) }
        return report
    }
}
