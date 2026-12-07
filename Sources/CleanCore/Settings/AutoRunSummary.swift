import Foundation

/// What the last auto-mode run did, kept in `settings.json`: the worktrees (when worktree auto mode was on) and each
/// always-safe category whose auto clean was on.
public struct AutoRunSummary: Sendable, Codable, Equatable {
    public var date: Date
    /// The worktree part was inside the report-only window and removed nothing.
    public var reportOnly: Bool
    public var removedCount: Int
    /// Measured from the volume, not added up from estimates.
    public var freedBytes: Int64
    /// Worktrees idle past the threshold that were kept because they hold local work.
    public var notifiedCount: Int
    /// One line per worktree that could not be removed (git or something unexpected went wrong).
    public var failures: [String]
    /// One line per worktree the last check before its removal left alone, with why: it changed since the
    /// plan, the safety re-check said no, or the run was stopped.
    public var refused: [String]
    /// How many worktrees the plan would remove; in a report-only run, what it would have removed.
    public var plannedCount: Int
    /// The `du` estimate of the planned worktrees.
    public var estimatedBytes: Int64
    /// Why the run stopped before the end of its plan, if it did.
    public var stopReason: RemovalStop?
    /// Planned worktrees not removed because the run stopped (never touched).
    public var stoppedCount: Int
    /// Worktree auto mode was on for this run; false when only always-safe categories ran (the worktree counts are
    /// then all zero and mean nothing). Files written before categories existed read as true.
    public var worktreesIncluded: Bool
    /// What each always-safe category did, in `AutoCleanCategory` order; empty when none was on.
    public var categories: [AutoCleanRun]

    public init(
        date: Date,
        reportOnly: Bool,
        removedCount: Int = 0,
        freedBytes: Int64 = 0,
        notifiedCount: Int = 0,
        failures: [String] = [],
        refused: [String] = [],
        plannedCount: Int = 0,
        estimatedBytes: Int64 = 0,
        stopReason: RemovalStop? = nil,
        stoppedCount: Int = 0,
        worktreesIncluded: Bool = true,
        categories: [AutoCleanRun] = []
    ) {
        self.date = date
        self.reportOnly = reportOnly
        self.removedCount = removedCount
        self.freedBytes = freedBytes
        self.notifiedCount = notifiedCount
        self.failures = failures
        self.refused = refused
        self.plannedCount = plannedCount
        self.estimatedBytes = estimatedBytes
        self.stopReason = stopReason
        self.stoppedCount = stoppedCount
        self.worktreesIncluded = worktreesIncluded
        self.categories = categories
    }

    private enum CodingKeys: String, CodingKey {
        case date, reportOnly, removedCount, freedBytes, notifiedCount, failures, refused, plannedCount, estimatedBytes
        case stopReason, stoppedCount, worktreesIncluded, categories
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.decodeIfPresent(Date.self, forKey: .date) ?? .distantPast
        reportOnly = try container.decodeIfPresent(Bool.self, forKey: .reportOnly) ?? true
        removedCount = try container.decodeIfPresent(Int.self, forKey: .removedCount) ?? 0
        freedBytes = try container.decodeIfPresent(Int64.self, forKey: .freedBytes) ?? 0
        notifiedCount = try container.decodeIfPresent(Int.self, forKey: .notifiedCount) ?? 0
        failures = try container.decodeIfPresent([String].self, forKey: .failures) ?? []
        refused = try container.decodeIfPresent([String].self, forKey: .refused) ?? []
        plannedCount = try container.decodeIfPresent(Int.self, forKey: .plannedCount) ?? 0
        estimatedBytes = try container.decodeIfPresent(Int64.self, forKey: .estimatedBytes) ?? 0
        // An unknown stop reason (a newer version wrote it) reads as "stopped" for the rules.
        if container.contains(.stopReason), (try? container.decodeNil(forKey: .stopReason)) == false {
            stopReason = (try? container.decode(RemovalStop.self, forKey: .stopReason)) ?? .rulesChanged
        } else {
            stopReason = nil
        }
        stoppedCount = try container.decodeIfPresent(Int.self, forKey: .stoppedCount) ?? 0
        worktreesIncluded = try container.decodeIfPresent(Bool.self, forKey: .worktreesIncluded) ?? true
        // A category a newer version wrote can't be read here: the lines are dropped, the run still reads.
        categories = (try? container.decodeIfPresent([AutoCleanRun].self, forKey: .categories)) ?? []
    }

    /// Bytes freed in this run: the worktrees' and every category's, measured.
    public var totalFreedBytes: Int64 { freedBytes + categories.map(\.freedBytes).reduce(0, +) }
}
