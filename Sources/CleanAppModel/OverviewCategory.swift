/// One card the Overview can show (PLAN §8.3): one per clean-up screen of the sidebar, with that screen's name,
/// icon and parts of the "can free" total, so a card's number is its screen's badge and its button opens it.
public enum OverviewCategory: String, CaseIterable, Identifiable, Sendable {
    case worktrees
    case projectFolders
    case toolCaches
    case dockerSimulators
    case derivedData

    public var id: String { rawValue }

    /// The screen it stands for and opens.
    public var section: SidebarSection {
        switch self {
        case .worktrees: .worktrees
        case .projectFolders: .projects
        case .toolCaches: .caches
        case .dockerSimulators: .dockerSimulators
        case .derivedData: .derivedData
        }
    }

    /// The screen's parts: the card adds up exactly what the screen's badge does.
    public var parts: [ReclaimSummary.Part] { section.reclaimParts }
    public var title: String { section.title }
    public var systemImage: String { section.systemImage }

    /// What the category is and why it can go, for the tree's tooltip on the Overview.
    public var hint: String {
        switch self {
        case .worktrees:
            "Extra checkouts of your repos that look finished. Removing one keeps its branch, so you can bring it back."
        case .projectFolders:
            "node_modules, .next, build and friends in projects you haven't touched in weeks. Your next install or "
                + "build makes them again."
        case .toolCaches:
            "Downloads that package managers keep, like npm, Yarn, pip, Homebrew and SwiftPM. They fetch what they "
                + "need again."
        case .dockerSimulators:
            "Stopped containers, dangling images and unused build cache, plus simulators Xcode can't use anymore. "
                + "Never volumes."
        case .derivedData:
            "Xcode's build data for projects that are no longer on this Mac."
        }
    }

    /// "Worktrees", "Worktrees or Docker & Simulators", "Worktrees, Tool caches or Xcode DerivedData".
    public static func names(_ categories: [OverviewCategory]) -> String {
        let titles = categories.map(\.title)
        guard titles.count > 1 else { return titles.first ?? "" }
        return titles.dropLast().joined(separator: ", ") + " or " + (titles.last ?? "")
    }
}
