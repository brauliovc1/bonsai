import CleanCore
import Foundation

/// What the Settings tab, the Overview row and the menu say about auto clean.
extension AutoModeModel {
    /// "Auto clean: off", "Auto clean: report-only until 15 Nov 2026 at 10:00", "Auto clean: on": every category that is
    /// on together; report-only only while each of them is.
    public var statusText: String {
        guard isAnyEnabled else { return "Auto clean: off" }
        if everythingOnIsReportOnly {
            return "Auto clean: report-only" + (lastTrialEnd.map { " until \(Self.dateText($0))" } ?? "")
        }
        return "Auto clean: on"
    }

    /// When the last report-only week of what is on ends; nil when nothing on is in one.
    var lastTrialEnd: Date? {
        settings.autoCleanSince.enabled.filter(isReportOnly).compactMap(reportOnlyEndsAt).max()
    }

    /// What is on, for the Overview row: "tool caches and Xcode DerivedData".
    var coveredText: String {
        CleanAllReport.list(settings.autoCleanSince.enabled.map(\.titleInSentence))
    }

    /// "Report-only until <date>: lists what it would clean and deletes nothing." for a category in its first week.
    public func reportOnlyText(_ category: AutoCleanCategory) -> String? {
        guard isReportOnly(category) else { return nil }
        let until = reportOnlyEndsAt(category).map { " until \(Self.dateText($0))" } ?? ""
        return "Report-only\(until): lists what it would clean and deletes nothing."
    }

    /// What the last run did, in one line.
    public var lastRunText: String {
        guard let run = lastRun else { return "Last run: never." }
        return "Last run: \(Self.dateText(run.date)), " + Self.describe(run)
    }

    /// What the last run left alone or could not clean, with why; one line each.
    public var lastRunDetails: [String] {
        (lastRun?.categories ?? []).flatMap { category in
            category.leftAlone.map { "Left alone (\(category.category.title)): \($0)" }
                + category.failures.map { "Failed (\(category.category.title)): \($0)" }
        }
    }

    /// When the next run may start. No closing period after a date: some locales end the time with one.
    public var nextRunText: String {
        guard isAnyEnabled else { return "Next run: none while auto clean is off." }
        if isRunning { return "Running now…" }
        guard let next = nextRun, next > now else {
            return "Next run: at the next check (daily, at launch and when the Mac wakes)."
        }
        return "Next run: after \(Self.dateText(next))"
    }

    /// One sentence per category: "Tool caches: cleaned 14 tool caches, freed 3.1 GB."
    static func describe(_ run: AutoRunSummary) -> String {
        run.categories.isEmpty ? "nothing cleaned." : run.categories.map(describe).joined(separator: " ")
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

    static func dateText(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}
