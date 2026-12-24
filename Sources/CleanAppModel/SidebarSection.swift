/// The main window's sidebar, in order (PLAN §8.3). The one list of screens: a new screen is a case here, a
/// model, a view, and a case in `MainWindowView.detail`. It lives in the model target so the Overview's buttons
/// and the badges can be tested without a window.
public enum SidebarSection: String, CaseIterable, Identifiable, Sendable {
    case overview
    case worktrees
    case projects
    case caches
    case dockerSimulators
    case derivedData
    case recentlyRemoved
    case claudeUsage
    case codexUsage
    case cursorUsage

    /// The sidebar's two groups.
    public enum Group: String, CaseIterable, Identifiable, Sendable {
        case cleanUp
        case historyAndInfo

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .cleanUp: "Clean up"
            case .historyAndInfo: "History and info"
            }
        }

        /// The group's screens, in sidebar order.
        public var sections: [SidebarSection] { SidebarSection.allCases.filter { $0.group == self } }
    }

    public var id: String { rawValue }

    public var group: Group {
        switch self {
        case .overview, .worktrees, .projects, .caches, .dockerSimulators, .derivedData: .cleanUp
        case .recentlyRemoved, .claudeUsage, .codexUsage, .cursorUsage: .historyAndInfo
        }
    }

    public var title: String {
        switch self {
        case .overview: "Overview"
        case .worktrees: "Worktrees"
        case .projects: "Project folders"
        case .caches: "Tool caches"
        case .dockerSimulators: "Docker & Simulators"
        case .derivedData: "Xcode DerivedData"
        case .recentlyRemoved: "Recently removed"
        case .claudeUsage: "Claude usage"
        case .codexUsage: "Codex usage"
        case .cursorUsage: "Cursor usage"
        }
    }

    /// An SF Symbol name.
    public var systemImage: String {
        switch self {
        case .overview: "leaf"
        case .worktrees: "arrow.triangle.branch"
        case .projects: "folder"
        case .caches: "archivebox"
        case .dockerSimulators: "shippingbox"
        case .derivedData: "hammer"
        case .recentlyRemoved: "clock.arrow.circlepath"
        case .claudeUsage: "sparkles"
        case .codexUsage: "terminal"
        case .cursorUsage: "cursorarrow.rays"
        }
    }

    /// The apps whose own icon the sidebar shows for this screen when one of them is installed, tried in order; the
    /// symbol otherwise. Bonsai ships no other company's logo: the icon comes from the app on this Mac.
    public var appBundleIdentifiers: [String] {
        switch self {
        case .claudeUsage: ["com.anthropic.claudefordesktop"]
        // The ChatGPT app is the one that carries Codex.
        case .codexUsage: ["com.openai.codex"]
        case .cursorUsage: ["com.todesktop.230313mzl4w4u92"]
        default: []
        }
    }

    /// The parts of the "can free" total this screen frees; its badge is their sum. None for the Overview (it
    /// shows the whole total) and the history and info screens.
    public var reclaimParts: [ReclaimSummary.Part] {
        switch self {
        case .worktrees: [.worktrees]
        case .projects: [.projectFolders]
        case .caches: [.toolCaches]
        case .dockerSimulators: [.docker, .simulators]
        case .derivedData: [.derivedData]
        case .overview, .recentlyRemoved, .claudeUsage, .codexUsage, .cursorUsage: []
        }
    }

    /// The trailing badge: what this screen can free ("56.5 GB"); nil when that is nothing. With Docker's upper bound in
    /// it, "≤ 12.7 GB": "Up to" leaves no room for the screen's name.
    public func badge(in summary: ReclaimSummary) -> String? {
        let bytes = summary.bytes(reclaimParts)
        guard bytes > 0 else { return nil }
        let isUpTo = summary.bytes(reclaimParts.filter(\.isUpperBound)) > 0
        return (isUpTo ? "≤ " : "") + DisplayText.bytes(bytes)
    }
}
