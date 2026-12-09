import Foundation

/// The AI coding tools, besides Claude, whose own data Bonsai measures (read-only): their sessions, worktrees,
/// databases and app data. See `CodingToolLayout` for where each keeps it.
public enum CodingTool: String, Sendable, Codable, CaseIterable, Identifiable {
    case codex
    case cursor

    public var id: String { rawValue }

    /// "Codex", "Cursor".
    public var name: String {
        switch self {
        case .codex: "Codex"
        case .cursor: "Cursor"
        }
    }
}
