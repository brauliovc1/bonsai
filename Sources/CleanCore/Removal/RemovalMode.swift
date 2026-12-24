/// Who asked for a cleanup.
public enum RemovalMode: String, Sendable, Codable, Hashable {
    case manual
    /// Only in logs from before 0.1.6, when auto mode could remove worktrees.
    case auto
}
