import CleanCore
import Foundation

/// One notification: what it says, which screen a click opens, and its buttons. Pure; `Notifier` shows it.
public struct NotificationContent: Sendable, Hashable {
    /// A button on the notification.
    public struct Action: Sendable, Hashable {
        public enum Kind: String, Sendable, CaseIterable {
            /// Cleans the always-safe set in the background (`CleanAllModel.cleanSafeSet`), then reports.
            case cleanSafeSet = "clean"
            /// Opens the main window with the one review (`CleanAllModel.begin`).
            case review
        }

        public var kind: Kind
        public var title: String

        public init(kind: Kind, title: String) {
            self.kind = kind
            self.title = title
        }
    }

    /// A new notification replaces the one with the same identifier (one per kind).
    public var identifier: String
    public var title: String
    public var body: String
    /// The screen the main window opens on when the notification is clicked.
    public var opens: SidebarSection
    /// Its buttons, in order; none for most.
    public var actions: [Action]

    public static let autoRunIdentifier = "auto-run"
    public static let lowSpaceIdentifier = "low-space"
    public static let safeCleanIdentifier = "safe-clean"

    public init(identifier: String, title: String, body: String, opens: SidebarSection, actions: [Action] = []) {
        self.identifier = identifier
        self.title = title
        self.body = body
        self.opens = opens
        self.actions = actions
    }

    /// What an auto-mode run reports, or nil when there is nothing to say (nothing planned, nothing kept for
    /// local work, nothing left alone, failed or stopped). A report-only run opens the Overview, a normal run
    /// Recently removed. The caller posts nothing when auto mode is off by the time the run ends.
    public static func autoRun(_ summary: AutoRunSummary, appName: String = "Bonsai") -> NotificationContent? {
        let worktrees = summary.worktreesIncluded ? worktreeRun(summary) : nil
        let categories = categoryRuns(summary.categories)
        let parts = [worktrees, categories].compactMap { $0 }
        guard !parts.isEmpty else { return nil }
        let opens: SidebarSection = parts.contains { $0.opens == .recentlyRemoved } ? .recentlyRemoved : .overview
        return NotificationContent(
            identifier: autoRunIdentifier, title: appName, body: parts.map(\.body).joined(separator: " "), opens: opens
        )
    }

    /// What the worktree part of a run says, or nil when it has nothing to say.
    private static func worktreeRun(_ summary: AutoRunSummary) -> (body: String, opens: SidebarSection)? {
        let localWork = summary.notifiedCount > 0
            ? " \(summary.notifiedCount) idle \(summary.notifiedCount == 1 ? "worktree has" : "worktrees have") local work."
            : ""
        if summary.reportOnly {
            guard summary.plannedCount > 0 || summary.notifiedCount > 0 else { return nil }
            let plan = summary.plannedCount > 0
                ? "would remove \(DisplayText.worktrees(summary.plannedCount)), about "
                    + "\(ByteFormatting.string(summary.estimatedBytes))."
                : "nothing to remove."
            return ("Auto mode (report only): \(plan)\(localWork) Nothing was deleted.", .overview)
        }

        let leftAlone = summary.refused.count
        let failed = summary.failures.count
        let stopped = summary.stopReason != nil
        guard summary.removedCount > 0 || summary.notifiedCount > 0 || leftAlone > 0 || failed > 0 || stopped
        else { return nil }
        var body = summary.removedCount > 0
            ? "Removed \(DisplayText.worktrees(summary.removedCount)), freed \(ByteFormatting.string(summary.freedBytes))."
            : "Auto mode removed nothing."
        body += localWork
        if leftAlone > 0 {
            body += " \(DisplayText.worktrees(leftAlone)) \(leftAlone == 1 ? "was" : "were") left alone after a last check."
        }
        if failed > 0 {
            body += " \(DisplayText.worktrees(failed)) could not be removed."
        }
        if let stop = summary.stopReason {
            body += " " + stop.sentence
        }
        return (body, .recentlyRemoved)
    }

    /// What the always-safe categories of a run say: what the report-only ones would clean, what the others cleaned
    /// and left alone; nil when none of them found anything.
    private static func categoryRuns(_ runs: [AutoCleanRun]) -> (body: String, opens: SidebarSection)? {
        var sentences: [String] = []
        let trial = runs.filter { $0.reportOnly && $0.plannedCount > 0 }
        if !trial.isEmpty {
            let what = trial.map { "\(phrase($0.category, count: $0.plannedCount)) (about \(ByteFormatting.string($0.estimatedBytes)))" }
            sentences.append("Auto clean (report only): would clean \(CleanAllReport.list(what)). Nothing was deleted.")
        }
        let real = runs.filter { !$0.reportOnly }
        let cleaned = real.filter { $0.cleanedCount > 0 }
        if !cleaned.isEmpty {
            let freed = cleaned.map(\.freedBytes).reduce(0, +)
            sentences.append("Auto clean cleaned \(CleanAllReport.list(cleaned.map { phrase($0.category, count: $0.cleanedCount) })), "
                + "freed \(ByteFormatting.string(freed)).")
        }
        let leftAlone = real.map(\.leftAlone.count).reduce(0, +)
        if leftAlone > 0 {
            sentences.append("\(leftAlone == 1 ? "1 item was" : "\(leftAlone) items were") left alone after a last check.")
        }
        let failed = real.map(\.failures.count).reduce(0, +)
        if failed > 0 {
            sentences.append("\(failed == 1 ? "1 item" : "\(failed) items") could not be cleaned.")
        }
        guard !sentences.isEmpty else { return nil }
        return (sentences.joined(separator: " "), cleaned.isEmpty ? .overview : .recentlyRemoved)
    }

    /// "14 tool caches", "2 DerivedData folders", "the dependency folders of 3 projects".
    static func phrase(_ category: AutoCleanCategory, count: Int) -> String {
        switch category {
        case .toolCaches: "\(count) tool \(count == 1 ? "cache" : "caches")"
        case .derivedData: "\(count) DerivedData \(count == 1 ? "folder" : "folders")"
        case .projectFolders: "the dependency folders of \(DisplayText.projects(count))"
        }
    }

    /// Free space fell below the warning. Opens the Overview. `safeBytes`: what the always-safe set holds (tool caches,
    /// orphaned DerivedData, dependency folders of idle projects), for a "Clean <size>" button that cleans it in the
    /// background. `canFreeBytes`: the whole total, for a "Review" button that opens the one review. Unknown or zero:
    /// no button.
    public static func lowSpace(
        freeBytes: Int64,
        warningGB: Int,
        volumeName: String?,
        safeBytes: Int64? = nil,
        canFreeBytes: Int64? = nil,
        appName: String = "Bonsai"
    ) -> NotificationContent {
        let volume = volumeName.map { " on \($0)" } ?? ""
        var actions: [Action] = []
        if let safeBytes, safeBytes > 0 {
            actions.append(Action(kind: .cleanSafeSet, title: "Clean \(DisplayText.bytes(safeBytes))"))
        }
        let next: String
        if let canFreeBytes, canFreeBytes > 0 {
            actions.append(Action(kind: .review, title: "Review"))
            next = "\(appName) can free about \(DisplayText.bytes(canFreeBytes))."
        } else {
            next = "Open \(appName) to see what can be removed."
        }
        let body = "Low disk space: \(FreeSpaceText.label(freeBytes)) free\(volume), below your \(warningGB) GB warning. " + next
        return NotificationContent(identifier: lowSpaceIdentifier, title: appName, body: body, opens: .overview, actions: actions)
    }

    /// What the notification's Clean did: what went and the space it freed, and the free space now (opens Recently
    /// removed); what it left alone; or why it couldn't run (opens the Overview).
    public static func safeClean(_ report: CleanAllReport, appName: String = "Bonsai") -> NotificationContent {
        let body: String
        var opens = SidebarSection.overview
        if let busy = report.busy {
            body = "Didn't clean: \(busy). Nothing was deleted; try again from \(appName)."
        } else if report.cleanedCount > 0 {
            let what = report.groups.filter { $0.cleanedCount > 0 }.map { group -> String in
                switch group.result {
                case .projectFolders(let light):
                    phrase(.projectFolders, count: light.outcomes.filter { $0.deletedCount > 0 }.count)
                case .toolCaches: phrase(.toolCaches, count: group.cleanedCount)
                case .derivedData: phrase(.derivedData, count: group.cleanedCount)
                default: group.title
                }
            }
            var text = "Cleaned \(CleanAllReport.list(what))"
                + (report.freedBytes.map { ", freed \(DisplayText.bytes($0))" } ?? "") + "."
            let left = report.notCleanedCount
            if left > 0 { text += " \(left == 1 ? "1 item was" : "\(left) items were") left alone after a last check." }
            if let free = report.freeAfter {
                text += " \(FreeSpaceText.label(free)) free\(report.volumeName.map { " on \($0)" } ?? "") now."
            }
            body = text
            opens = .recentlyRemoved
        } else if report.notCleanedCount > 0 {
            body = "Nothing was cleaned: \(report.notCleanedCount == 1 ? "1 item was" : "\(report.notCleanedCount) items were") "
                + "left alone after a last check."
        } else {
            body = "Nothing needed cleaning: no tool cache, DerivedData folder or idle project's dependencies were ready."
        }
        return NotificationContent(identifier: safeCleanIdentifier, title: appName, body: body, opens: opens)
    }
}
