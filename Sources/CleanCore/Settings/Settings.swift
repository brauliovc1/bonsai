import Foundation

/// The settings shared by the app and the CLI (`<settingsDir>/settings.json`, PLAN §3).
///
/// Every key is optional when decoding: a file with only some keys gets defaults for the rest, and keys
/// this version does not know are ignored (such as `autoEnabled`, `autoEnabledAt` and `includeClaudeInAuto`, from when
/// auto mode could remove worktrees, before 0.1.6).
public struct Settings: Sendable, Codable, Equatable {
    /// The days `idleThresholdDays` may be (PLAN §3). Below it, a worktree touched last week would be
    /// ready to remove.
    public static let idleThresholdRange = 7...365

    /// Folders to scan; empty = the default root (`~/Documents/GitHub`). `~` is expanded. Only folders
    /// `ScanRootRule` accepts are used; the others are reported (`refusedScanRoots`) and skipped.
    public var scanRoots: [String]
    /// A worktree or project counts as idle after this many days without activity (PLAN §4.3).
    public var idleThresholdDays: Int
    public var lowSpaceWarningGB: Int
    /// Auto clean of a category only reports, and deletes nothing, for this many days after it is turned on.
    public var reportOnlyDays: Int
    public var lastAutoRun: AutoRunSummary?
    /// When the app last showed the low-disk-space notification (at most one a day).
    public var lowSpaceNotifiedAt: Date?
    /// Auto clean of the always-safe categories (tool caches, orphaned DerivedData, dependency folders of idle
    /// projects): when each was turned on; nil: off. They share one daily run, each report-only for
    /// `reportOnlyDays` after it is turned on.
    public var autoCleanSince: AutoCleanSwitches
    /// The app's menu-bar icon shows the bar of what Bonsai can free beside the tree; off, the tree alone, which takes
    /// less room in a full menu bar.
    public var menuBarShowsBar: Bool
    /// The menu-bar icon's colour in each level of free space: standard is the menu bar's own colours, orange below the
    /// low-space warning and red under half of it. The low-space notification comes whatever the colours.
    public var menuBarColors: MenuBarColors

    public init(
        scanRoots: [String] = [],
        idleThresholdDays: Int = 30,
        lowSpaceWarningGB: Int = 10,
        reportOnlyDays: Int = 7,
        lastAutoRun: AutoRunSummary? = nil,
        lowSpaceNotifiedAt: Date? = nil,
        autoCleanSince: AutoCleanSwitches = AutoCleanSwitches(),
        menuBarShowsBar: Bool = true,
        menuBarColors: MenuBarColors = .standard
    ) {
        self.scanRoots = scanRoots
        self.idleThresholdDays = idleThresholdDays
        self.lowSpaceWarningGB = lowSpaceWarningGB
        self.reportOnlyDays = reportOnlyDays
        self.lastAutoRun = lastAutoRun
        self.lowSpaceNotifiedAt = lowSpaceNotifiedAt
        self.autoCleanSince = autoCleanSince
        self.menuBarShowsBar = menuBarShowsBar
        self.menuBarColors = menuBarColors
    }

    private enum CodingKeys: String, CodingKey {
        case scanRoots, idleThresholdDays, lowSpaceWarningGB, reportOnlyDays, lastAutoRun, lowSpaceNotifiedAt
        case autoCleanSince, menuBarShowsBar, menuBarColors
    }

    public init(from decoder: Decoder) throws {
        let defaults = Settings()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        scanRoots = try container.decodeIfPresent([String].self, forKey: .scanRoots) ?? defaults.scanRoots
        idleThresholdDays = try container.decodeIfPresent(Int.self, forKey: .idleThresholdDays)
            ?? defaults.idleThresholdDays
        lowSpaceWarningGB = try container.decodeIfPresent(Int.self, forKey: .lowSpaceWarningGB)
            ?? defaults.lowSpaceWarningGB
        reportOnlyDays = try container.decodeIfPresent(Int.self, forKey: .reportOnlyDays) ?? defaults.reportOnlyDays
        lastAutoRun = try container.decodeIfPresent(AutoRunSummary.self, forKey: .lastAutoRun)
        lowSpaceNotifiedAt = try container.decodeIfPresent(Date.self, forKey: .lowSpaceNotifiedAt)
        autoCleanSince = try container.decodeIfPresent(AutoCleanSwitches.self, forKey: .autoCleanSince)
            ?? defaults.autoCleanSince
        menuBarShowsBar = try container.decodeIfPresent(Bool.self, forKey: .menuBarShowsBar) ?? defaults.menuBarShowsBar
        menuBarColors = try container.decodeIfPresent(MenuBarColors.self, forKey: .menuBarColors) ?? defaults.menuBarColors
    }

    /// What makes these settings unusable; empty when they are fine. A threshold below 7 days would make
    /// a worktree used last week ready to remove.
    public var problems: [String] {
        var problems: [String] = []
        let range = Self.idleThresholdRange
        if !range.contains(idleThresholdDays) {
            problems.append("idleThresholdDays must be \(range.lowerBound) to \(range.upperBound) (is \(idleThresholdDays))")
        }
        if reportOnlyDays < 0 { problems.append("reportOnlyDays must not be negative (is \(reportOnlyDays))") }
        return problems
    }

    /// The threshold the rules apply: never below the lowest allowed, whatever was set in code.
    public var effectiveIdleThresholdDays: Int { max(Self.idleThresholdRange.lowerBound, idleThresholdDays) }

    /// `scanRoots` as canonical folders (`~` expanded against `home`, symlinks resolved), without the ones
    /// `ScanRootRule` refuses.
    public func scanRootURLs(home: URL) -> [URL] {
        let rule = ScanRootRule(home: home)
        return writtenScanRoots(home: home).compactMap { rule.canonical($0) }.uniqued()
    }

    /// The saved roots that are skipped, with why.
    public func refusedScanRoots(home: URL) -> [ScanRootRule.Refusal] {
        let rule = ScanRootRule(home: home)
        return writtenScanRoots(home: home).compactMap { root in
            if case .failure(let refusal) = rule.accept(root) { refusal } else { nil }
        }
    }

    private func writtenScanRoots(home: URL) -> [URL] {
        scanRoots.filter { !$0.isEmpty }.map { CleanEnvironment.expand($0, home: home) }
    }

    /// The auto clean of any category is on: the daily run has something to do.
    public var anyAutoEnabled: Bool { !autoCleanSince.enabled.isEmpty }

    public func isAutoCleanEnabled(_ category: AutoCleanCategory) -> Bool { autoCleanSince[category] != nil }

    /// The end of a category's report-only week, or nil while its auto clean is off.
    public func reportOnlyEndsAt(_ category: AutoCleanCategory) -> Date? {
        autoCleanSince[category].map { $0.addingTimeInterval(TimeInterval(reportOnlyDays) * 86_400) }
    }

    /// True inside a category's report-only week (and while it is off: when in doubt, nothing is deleted).
    public func isReportOnly(_ category: AutoCleanCategory, now: Date) -> Bool {
        guard let end = reportOnlyEndsAt(category) else { return true }
        return now < end
    }
}
