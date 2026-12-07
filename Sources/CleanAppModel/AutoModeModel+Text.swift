import CleanCore
import Foundation

/// What the Settings tab, the Overview row and the menu say about auto mode.
extension AutoModeModel {
    /// "Auto mode: off", "Auto mode: report-only until 15 Nov 2026 at 10:00", "Auto mode: on": everything that is on
    /// together (worktrees and the always-safe categories); report-only only while every part of it is.
    public var statusText: String {
        guard isAnyEnabled else { return "Auto mode: off" }
        if everythingOnIsReportOnly {
            return "Auto mode: report-only" + (lastTrialEnd.map { " until \(Self.dateText($0))" } ?? "")
        }
        return "Auto mode: on"
    }

    /// When the last report-only week of what is on ends; nil when nothing on is in one.
    var lastTrialEnd: Date? {
        var ends = settings.autoCleanSince.enabled.filter(isReportOnly).compactMap(reportOnlyEndsAt)
        if isReportOnly, let end = reportOnlyEndsAt { ends.append(end) }
        return ends.max()
    }

    /// What is on, for the Overview row: "worktrees, tool caches and Xcode DerivedData".
    var coveredText: String {
        var names = isEnabled ? ["worktrees"] : []
        names += settings.autoCleanSince.enabled.map(\.titleInSentence)
        return CleanAllReport.list(names)
    }

    /// "Report-only until <date>: lists what it would clean and deletes nothing." for a category in its first week.
    public func reportOnlyText(_ category: AutoCleanCategory) -> String? {
        guard isReportOnly(category) else { return nil }
        let until = reportOnlyEndsAt(category).map { " until \(Self.dateText($0))" } ?? ""
        return "Report-only\(until): lists what it would clean and deletes nothing."
    }

    /// "Report-only until <date>: it lists what it would remove and deletes nothing." while in the window.
    public var reportOnlyText: String? {
        guard isReportOnly else { return nil }
        let until = reportOnlyEndsAt.map { " until \(Self.dateText($0))" } ?? ""
        return "Report-only\(until): auto mode lists what it would remove and deletes nothing."
    }

    /// What the last run did, in one line.
    public var lastRunText: String {
        guard let run = lastRun else { return "Last run: never." }
        return "Last run: \(Self.dateText(run.date)), " + Self.describe(run)
    }

    /// What the last run left alone or could not remove or clean, with why; one line each.
    public var lastRunDetails: [String] {
        guard let run = lastRun else { return [] }
        let categories = run.categories.flatMap { category in
            category.leftAlone.map { "Left alone (\(category.category.title)): \($0)" }
                + category.failures.map { "Failed (\(category.category.title)): \($0)" }
        }
        return run.refused.map { "Left alone: \($0)" } + run.failures.map { "Failed: \($0)" } + categories
    }

    /// When the next run may start. No closing period after a date: some locales end the time with one.
    public var nextRunText: String {
        guard isAnyEnabled else { return "Next run: none while auto mode is off." }
        if isRunning { return "Running now…" }
        guard let next = nextRun, next > now else {
            return "Next run: at the next check (daily, at launch and when the Mac wakes)."
        }
        return "Next run: after \(Self.dateText(next))"
    }

    public static let idleThresholdNote = "Change it in General."
    /// Under "Include Claude worktrees" (PLAN §4.1, exact copy).
    /// Under "Include Claude worktrees": about all of them, so not the per-worktree sentence ("This worktree…").
    public static let claudeWarning = "Off: auto clean leaves worktrees made by Claude alone. Removing one deletes "
        + "its session's folder, so that session can't continue where it left off. Branches are kept either way."

    /// "report only: would remove 2 worktrees (about 1.2 GB), 1 with local work.", then a sentence per category:
    /// "Tool caches: cleaned 14 tool caches, freed 3.1 GB."
    static func describe(_ run: AutoRunSummary) -> String {
        let categories = run.categories.map(describe)
        guard run.worktreesIncluded else {
            return categories.isEmpty ? "nothing was on." : categories.joined(separator: " ")
        }
        return ([describeWorktrees(run)] + categories).joined(separator: " ")
    }

    /// "Tool caches: report only, would clean 14 tool caches (about 3.2 GB).", "Xcode DerivedData: cleaned 2 DerivedData
    /// folders, freed 140 KB, 1 left alone."
    static func describe(_ run: AutoCleanRun) -> String {
        var parts: [String] = []
        if run.reportOnly {
            parts.append(run.plannedCount > 0
                ? "report only, would clean \(NotificationContent.phrase(run.category, count: run.plannedCount)) "
                    + "(about \(ByteFormatting.string(run.estimatedBytes)))"
                : "report only, nothing to clean")
        } else {
            parts.append(run.cleanedCount > 0
                ? "cleaned \(NotificationContent.phrase(run.category, count: run.cleanedCount)), "
                    + "freed \(ByteFormatting.string(run.freedBytes))"
                : "nothing cleaned")
        }
        if !run.leftAlone.isEmpty { parts.append("\(run.leftAlone.count) left alone") }
        if !run.failures.isEmpty { parts.append("\(run.failures.count) failed") }
        return "\(run.category.title): " + parts.joined(separator: ", ") + "."
    }

    private static func describeWorktrees(_ run: AutoRunSummary) -> String {
        var parts: [String] = []
        if run.reportOnly {
            parts.append(run.plannedCount > 0
                ? "report only: would remove \(DisplayText.worktrees(run.plannedCount)) "
                    + "(about \(ByteFormatting.string(run.estimatedBytes)))"
                : "report only: nothing to remove")
        } else {
            parts.append(run.removedCount > 0
                ? "removed \(DisplayText.worktrees(run.removedCount)), freed \(ByteFormatting.string(run.freedBytes))"
                : "removed nothing")
        }
        if run.notifiedCount > 0 { parts.append("\(run.notifiedCount) with local work") }
        if !run.refused.isEmpty { parts.append("\(run.refused.count) left alone") }
        if !run.failures.isEmpty { parts.append("\(run.failures.count) failed") }
        return parts.joined(separator: ", ") + "." + (run.stopReason.map { " " + $0.sentence } ?? "")
    }

    static func dateText(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}
