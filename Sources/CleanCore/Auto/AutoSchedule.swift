import Foundation

/// When auto clean runs. Pure: the app's daily check, launch check and wake check all ask these.
public enum AutoSchedule {
    /// At most one run per this many seconds (a day).
    public static let interval: TimeInterval = 86_400
    /// The background activity asks every hour (10 minutes tolerance), so a run starts within about an hour
    /// of being due, and never sooner than `interval` after the last one.
    public static let checkInterval: TimeInterval = 3_600
    public static let checkTolerance: TimeInterval = 600
    /// After a wake the check waits this long: right after waking a Mac can be too busy for timed work.
    public static let wakeDelay: Duration = .seconds(5 * 60)

    /// True when the auto clean of any category is on (they share one daily run) and it has not run in the last 24
    /// hours. A last run dated after `now` (the clock was set back) counts as old; otherwise it would wait until that
    /// date.
    public static func shouldRun(now: Date, settings: Settings) -> Bool {
        guard settings.anyAutoEnabled else { return false }
        guard let last = settings.lastAutoRun?.date, last <= now else { return true }
        return now.timeIntervalSince(last) >= interval
    }

    /// The earliest moment the next run may start: `now` when one is due, nil when no category's auto clean is on.
    public static func nextRun(now: Date, settings: Settings) -> Date? {
        guard settings.anyAutoEnabled else { return nil }
        guard let last = settings.lastAutoRun?.date, last <= now else { return now }
        return max(now, last.addingTimeInterval(interval))
    }
}
