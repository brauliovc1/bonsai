import Foundation

/// The Overview's auto clean row (PLAN §8.3): "Auto clean is off · Can clean caches and build folders once a day… ·
/// Turn on…", "Auto clean is on, next run tonight", "Auto clean is report-only until 15 Nov".
public struct AutoCleanLine: Equatable, Sendable {
    public let title: String
    public let detail: String
    /// Opens the Settings window's auto clean tab.
    public let buttonTitle: String
    public let isRunning: Bool
    /// Auto clean is on (its icon is jade, not grey).
    public let isOn: Bool

    @MainActor
    public init(autoMode: AutoModeModel) {
        let now = autoMode.app.environment.now()
        isRunning = autoMode.isRunning
        isOn = autoMode.isAnyEnabled
        guard autoMode.isAnyEnabled else {
            title = "Auto clean is off"
            detail = "Once a day, it can clean tool caches, old build data and dependency folders of idle projects."
            buttonTitle = "Turn on…"
            return
        }
        buttonTitle = "Settings…"
        let last = autoMode.isRunning ? "Running now…" : autoMode.lastRunText
        let covers = "Covers \(autoMode.coveredText). "
        if autoMode.everythingOnIsReportOnly {
            let until = autoMode.lastTrialEnd.map { " until \(Self.day($0))" } ?? ""
            title = "Auto clean is report-only\(until)"
            detail = covers + "It lists what it would clean and deletes nothing yet. \(last)"
        } else {
            title = "Auto clean is on, next run \(Self.nextRun(autoMode.nextRun, now: now))"
            detail = covers + last
        }
    }

    /// "tonight", "today at 10:00", "tomorrow", "on 15 Nov", "at the next check".
    static func nextRun(_ next: Date?, now: Date, calendar: Calendar = .current) -> String {
        guard let next, next > now else { return "at the next check" }
        if calendar.isDate(next, inSameDayAs: now) {
            return calendar.component(.hour, from: next) >= 18 ? "tonight" : "today at \(next.formatted(date: .omitted, time: .shortened))"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(next, inSameDayAs: tomorrow) {
            return "tomorrow"
        }
        return "on \(day(next))"
    }

    /// "15 Nov".
    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }
}
