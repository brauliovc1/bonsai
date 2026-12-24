/// One word for a worktree's verdict: the STATUS column of `scan`.
public enum WorktreeStatus: Sendable, Hashable {
    /// Passes every check: clean, pushed, idle past the threshold, nothing to look at first.
    case autoReady
    /// Can be removed, with something to know first (its notes).
    case safe
    /// Can't be removed; the reason is the first blocker that is not "in use".
    case blocked(SafetyReason)
    /// Only blocked because a process has its working folder inside.
    case inUse

    public var label: String {
        switch self {
        case .autoReady: "READY"
        case .safe: "SAFE"
        case .blocked(let reason): "BLOCKED: \(reason.label)"
        case .inUse: "IN USE"
        }
    }

    /// The `--status` filter group: `ready`, `safe` or `blocked` (in use counts as blocked).
    public var group: String {
        switch self {
        case .autoReady: "ready"
        case .safe: "safe"
        case .blocked, .inUse: "blocked"
        }
    }
}
