/// The verdict for one worktree (PLAN §4.1), with the manual and auto columns computed separately.
public struct SafetyReport: Sendable, Hashable {
    /// Reasons that block a removal. Ordered most important first.
    public var blockers: [SafetyReason]
    /// Reasons that don't block a removal but are shown with it. Some of them keep it from being "ready".
    public var notes: [SafetyReason]
    /// Every reason it isn't "ready" (`WorktreeStatus.autoReady`): all blockers plus the notes that need a look first.
    public var autoBlockers: [SafetyReason]
    public var manualAllowed: Bool
    public var autoEligible: Bool

    public init(blockers: [SafetyReason], notes: [SafetyReason], autoBlockers: [SafetyReason]) {
        self.blockers = blockers
        self.notes = notes
        self.autoBlockers = autoBlockers
        self.manualAllowed = blockers.isEmpty
        self.autoEligible = blockers.isEmpty && autoBlockers.isEmpty
    }

    public var status: WorktreeStatus {
        if autoEligible { return .autoReady }
        if manualAllowed { return .safe }
        if let first = blockers.first(where: { !$0.isInUse }) { return .blocked(first) }
        return .inUse
    }

    /// The notes that need a look first: they keep it from being "ready" but don't block its removal.
    public var autoOnlyBlockers: [SafetyReason] {
        autoBlockers.filter { !blockers.contains($0) }
    }
}
